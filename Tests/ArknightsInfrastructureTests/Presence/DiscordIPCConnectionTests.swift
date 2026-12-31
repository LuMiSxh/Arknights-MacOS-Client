// SPDX-License-Identifier: MPL-2.0

import ArknightsTestSupport
import Foundation
import Synchronization
import Testing

@testable import ArknightsInfrastructure

struct DiscordIPCConnectionTests {
	@Test
	func handshakeTimeoutFiresThroughTheInjectedClock() async throws {
		let stream = MemoryStream()
		let clock = RecordingClock()
		let connection = DiscordIPCConnection(
			maximumPayloadBytes: 4_096,
			handshakeTimeout: .seconds(30),
			clock: clock,
			openStream: { stream }
		)

		await expectConnectError(connection) { error in
			guard case .handshakeTimedOut = error else { return false }
			return true
		}
		#expect(clock.sleeps.count == 1)
	}

	@Test
	func errorDuringTheHandshakeFailsConnectWithTheDiscordError() async throws {
		let stream = MemoryStream()
		let connection = Self.connection(on: stream)
		try stream.send(.frame, json: #"{"evt":"ERROR","data":{"code":4000,"message":"bad id"}}"#)

		await expectConnectError(connection) { error in
			guard case .discordError(let code, let message) = error else { return false }
			return code == 4000 && message == "bad id"
		}
	}

	@Test
	func peerEndOfFileResumesDisconnectWaiters() async throws {
		let stream = MemoryStream()
		try stream.send(.frame, json: #"{"evt":"READY"}"#)
		let connection = Self.connection(on: stream)
		try await connection.connect(clientID: Self.clientID)

		async let first: Void = connection.waitForDisconnect()
		async let second: Void = connection.waitForDisconnect()
		stream.closePeer()
		_ = await (first, second)
		await connection.waitForDisconnect()
	}

	@Test(arguments: [
		"[1, 2]",

		#"{"evt":5}"#,
		#"{"evt":"ERROR","data":[1]}"#,
		#"{"evt":"ERROR","data":{"code":"x","message":3}}"#,
	])
	func unexpectedPayloadShapesKeepTheConnectionOpen(payload: String) async throws {
		let stream = MemoryStream()
		try stream.send(.frame, json: #"{"evt":"READY"}"#)
		let connection = Self.connection(on: stream)
		try await connection.connect(clientID: Self.clientID)

		try stream.send(.frame, json: payload)
		try stream.send(.ping, json: "{}")

		// A pong after the odd payload shows the connection processed it and stayed open.
		#expect(try await stream.readFrame(opcode: .pong) != nil)
		await connection.disconnect()
	}

	@Test
	func cancellingTheConnectingTaskThrowsCancellationError() async throws {
		let stream = MemoryStream()
		let connection = Self.connection(on: stream, clock: ParkedClock())
		let attempt = Task { try await connection.connect(clientID: Self.clientID) }

		// The peer sees the handshake once the connection waits for READY.
		#expect(try await stream.readFrame(opcode: .handshake) != nil)
		attempt.cancel()

		do {
			try await attempt.value
			Issue.record("connect returned without a READY dispatch.")
		} catch is CancellationError {
		}
		await connection.waitForDisconnect()
	}

	// Without the stall timer this send never returns, so the time limit turns a hang into a failure.
	@Test(.timeLimit(.minutes(1)))
	func stalledWriteTimesOutAndClosesTheConnection() async throws {
		let stream = MemoryStream()
		try stream.send(.frame, json: #"{"evt":"READY"}"#)
		let connection = Self.connection(on: stream, clock: ExpiringWriteClock())
		try await connection.connect(clientID: Self.clientID)
		stream.stallSends()

		do {
			try await connection.setActivity(nil, pid: 42)
			Issue.record("setActivity returned although the frame was never written.")
		} catch DiscordIPCError.writeFailed(let code) {
			#expect(code == ETIMEDOUT)
		}
		await connection.waitForDisconnect()
	}

	private static func connection(
		on stream: MemoryStream,
		clock: any Clock<Duration> = ParkedClock()
	) -> DiscordIPCConnection {
		DiscordIPCConnection(
			maximumPayloadBytes: 4_096,
			handshakeTimeout: .seconds(30),
			clock: clock,
			openStream: { stream }
		)
	}

	private func expectConnectError(
		_ connection: DiscordIPCConnection,
		matching matches: (DiscordIPCError) -> Bool
	) async {
		do {
			try await connection.connect(clientID: Self.clientID)
			Issue.record("connect returned without a READY dispatch.")
		} catch let error as DiscordIPCError {
			#expect(matches(error), "Unexpected error \(error).")
		} catch {
			Issue.record("Unexpected error \(error).")
		}
	}

	private static let clientID = "1539589207381770261"
}

/// Expires the one-second write bound at once and parks the longer handshake timer.
private struct ExpiringWriteClock: Clock {
	typealias Instant = ParkedClock.Instant

	var now: Instant { ParkedClock().now }
	var minimumResolution: Duration { ParkedClock().minimumResolution }

	func sleep(until deadline: Instant, tolerance: Duration?) async throws {
		if now.duration(to: deadline) > .seconds(1) {
			try await ParkedClock().sleep(until: deadline, tolerance: tolerance)
		}
	}
}

/// An in-memory stream. The test plays Discord's end of it.
private final class MemoryStream: DiscordIPCStream {
	private let toConnection = Channel()
	private let toPeer = Channel()
	/// Never carries data; finishing it releases a stalled send.
	private let cancellation = Channel()
	private let state = Mutex((isStalled: false, received: Data()))

	func receive() async -> Data? {
		await toConnection.next()
	}

	nonisolated(nonsending) func send(_ data: Data) async throws {
		if state.withLock({ $0.isStalled }) {
			_ = await cancellation.next()
			throw DiscordIPCError.writeFailed(ECANCELED)
		}
		toPeer.push(data)
	}

	func cancel() {
		toConnection.finish()
		toPeer.finish()
		cancellation.finish()
	}

	func stallSends() {
		state.withLock { $0.isStalled = true }
	}

	func closePeer() {
		toConnection.finish()
	}

	func send(_ opcode: DiscordIPCOpcode, json: String) throws {
		toConnection.push(
			try DiscordIPCFrameCodec.encode(
				DiscordIPCFrame(opcode: opcode, payload: Data(json.utf8)),
				maximumPayloadBytes: 4_096
			))
	}

	/// Waits for a frame with `opcode`, skipping others. Returns nil after the connection closes.
	func readFrame(opcode: DiscordIPCOpcode) async throws -> DiscordIPCFrame? {
		while true {
			while let frame = try state.withLock({
				try DiscordIPCFrameCodec.decode(from: &$0.received, maximumPayloadBytes: 4_096)
			}) {
				if frame.opcode == opcode { return frame }
			}
			guard let chunk = await toPeer.next() else { return nil }
			state.withLock { $0.received.append(chunk) }
		}
	}
}

/// A one-reader queue of chunks that returns nil once finished and drained.
private final class Channel: Sendable {
	private struct State {
		var chunks: [Data] = []
		var isFinished = false
		var reader: CheckedContinuation<Data?, Never>?
	}

	private let state = Mutex(State())

	func push(_ chunk: Data) {
		let reader = state.withLock { state in
			let reader = state.reader
			state.reader = nil
			if reader == nil { state.chunks.append(chunk) }
			return reader
		}
		reader?.resume(returning: chunk)
	}

	func finish() {
		let reader = state.withLock { state in
			let reader = state.reader
			state.reader = nil
			state.isFinished = true
			return reader
		}
		reader?.resume(returning: nil)
	}

	func next() async -> Data? {
		// Cancellation finishes the channel, so a test time limit can end a stuck wait.
		await withTaskCancellationHandler {
			await withCheckedContinuation { continuation in
				state.withLock { state in
					if !state.chunks.isEmpty {
						continuation.resume(returning: state.chunks.removeFirst())
					} else if state.isFinished {
						continuation.resume(returning: nil)
					} else {
						state.reader = continuation
					}
				}
			}
		} onCancel: {
			finish()
		}
	}
}
