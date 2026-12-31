// SPDX-License-Identifier: MPL-2.0

import Foundation

enum DiscordIPCError: Error, Sendable {
	case socketUnavailable
	case writeFailed(Int32)
	case readFailed(Int32)
	case connectionClosed
	case handshakeTimedOut
	case invalidMessage
	case discordError(code: Int, message: String)
}

package struct DiscordIPCTimestamps: Encodable, Equatable, Sendable {
	/// Milliseconds since the Unix epoch. Discord renders the elapsed time from this value.
	package var start: Int64

	package init(start: Int64) {
		self.start = start
	}
}

package struct DiscordIPCActivity: Encodable, Equatable, Sendable {
	package var details: String
	package var state: String?
	package var timestamps: DiscordIPCTimestamps?
	package var assets: DiscordIPCAssets?
	package var buttons: [DiscordIPCButton]?

	package init(
		details: String,
		state: String? = nil,
		timestamps: DiscordIPCTimestamps? = nil,
		assets: DiscordIPCAssets? = nil,
		buttons: [DiscordIPCButton]? = nil
	) {
		self.details = details
		self.state = state
		self.timestamps = timestamps
		self.assets = assets
		self.buttons = buttons
	}
}

package struct DiscordIPCAssets: Encodable, Equatable, Sendable {
	package var smallImage: String?
	package var largeImage: String?
	package var smallText: String?
	package var largeText: String?

	package init(
		smallImage: String? = nil,
		largeImage: String? = nil,
		smallText: String? = nil,
		largeText: String? = nil
	) {
		self.smallImage = smallImage
		self.largeImage = largeImage
		self.smallText = smallText
		self.largeText = largeText
	}

	private enum CodingKeys: String, CodingKey {
		case smallImage = "small_image"
		case largeImage = "large_image"
		case smallText = "small_text"
		case largeText = "large_text"
	}
}

package struct DiscordIPCButton: Encodable, Equatable, Sendable {
	package var label: String
	package var url: String

	package init(label: String, url: String) {
		self.label = label
		self.url = url
	}
}

/// Opens Discord's local IPC socket, performs the handshake, and sends activity updates.
///
/// One instance owns one socket. The caller creates a new connection for each attempt. The actor
/// confines the protocol state; a `DiscordIPCStream` owns the socket.
package actor DiscordIPCConnection {
	private let maximumPayloadBytes: Int
	private let handshakeTimeout: Duration
	private let clock: any Clock<Duration>
	private let reportProtocolError: @Sendable (String) -> Void
	private let openStream: @Sendable () async throws -> any DiscordIPCStream
	private var stream: (any DiscordIPCStream)?
	private var handshakeTimer: Task<Void, Never>?
	private var buffer = Data()
	private var handshakeContinuation: CheckedContinuation<Void, any Error>?
	private var disconnectContinuations: [CheckedContinuation<Void, Never>] = []
	private var closeReason: (any Error)?
	private var isReady = false
	private var isClosed: Bool { closeReason != nil }

	// Actors cannot have convenience initializers, so both initializers set the stored properties.
	package init(
		maximumPayloadBytes: Int,
		handshakeTimeout: Duration,
		socketURLs: [URL]? = nil,
		clock: any Clock<Duration> = ContinuousClock(),
		reportProtocolError: @escaping @Sendable (String) -> Void = { _ in }
	) {
		let urls = socketURLs ?? DiscordIPCSocket.candidateURLs()
		self.maximumPayloadBytes = maximumPayloadBytes
		self.handshakeTimeout = handshakeTimeout
		self.clock = clock
		self.reportProtocolError = reportProtocolError
		self.openStream = { try await DiscordIPCSocketStream.open(firstOf: urls) }
	}

	// Tests supply an in-memory stream because the test harness denies sockets.
	init(
		maximumPayloadBytes: Int,
		handshakeTimeout: Duration,
		clock: any Clock<Duration> = ContinuousClock(),
		reportProtocolError: @escaping @Sendable (String) -> Void = { _ in },
		openStream: @escaping @Sendable () async throws -> any DiscordIPCStream
	) {
		self.maximumPayloadBytes = maximumPayloadBytes
		self.handshakeTimeout = handshakeTimeout
		self.clock = clock
		self.reportProtocolError = reportProtocolError
		self.openStream = openStream
	}

	deinit {
		handshakeTimer?.cancel()
		stream?.cancel()
	}

	/// Longest wait for Discord to accept a frame before the connection closes.
	private static let writeStallTimeout: Duration = .seconds(1)

	/// Connects and returns after Discord sends the `READY` dispatch.
	package func connect(clientID: String) async throws {
		let handshake = try Self.handshakeFrame(
			clientID: clientID,
			maximumPayloadBytes: maximumPayloadBytes
		)
		try await beginConnect(handshake)
	}

	private func beginConnect(_ handshake: Data) async throws {
		guard !isClosed else { throw DiscordIPCError.connectionClosed }
		let stream: any DiscordIPCStream
		do {
			stream = try await openStream()
		} catch {
			close(error: error)
			throw error
		}
		guard !isClosed else {
			stream.cancel()
			throw DiscordIPCError.connectionClosed
		}
		if Task.isCancelled {
			stream.cancel()
			close(error: CancellationError())
			throw CancellationError()
		}
		self.stream = stream
		startReading(stream)
		// Every resumption nils `handshakeContinuation` first, so the READY, timeout, close, and
		// cancellation paths cannot resume it twice. The cancel hop runs on the actor after the
		// continuation is stored, because the body below stores it without suspending.
		try await withTaskCancellationHandler {
			try await withCheckedThrowingContinuation {
				(continuation: CheckedContinuation<Void, any Error>) in
				handshakeContinuation = continuation
				startHandshakeTimer()
				Task { await self.sendHandshake(handshake) }
			}
		} onCancel: {
			Task { await self.cancelConnect() }
		}
	}

	private func cancelConnect() {
		guard handshakeContinuation != nil else { return }
		close(error: CancellationError())
	}

	private func sendHandshake(_ frame: Data) async {
		do {
			// The handshake timeout bounds this write.
			try await stream?.send(frame)
		} catch {
			close(error: error)
		}
	}

	/// Sends one `SET_ACTIVITY` command. A nil activity clears presence.
	package func setActivity(_ activity: DiscordIPCActivity?, pid: Int32) async throws {
		let frame = try Self.activityFrame(
			activity,
			pid: pid,
			maximumPayloadBytes: maximumPayloadBytes
		)
		guard !isClosed, isReady else { throw DiscordIPCError.connectionClosed }
		try await send(frame)
	}

	/// Returns when Discord closes the socket or the caller disconnects.
	package func waitForDisconnect() async {
		await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
			if isClosed {
				continuation.resume()
			} else {
				disconnectContinuations.append(continuation)
			}
		}
	}

	package func disconnect() async {
		close(error: nil)
	}

	// The task holds the actor only while it handles a chunk, so an abandoned connection can
	// deinit and cancel the stream.
	private func startReading(_ stream: any DiscordIPCStream) {
		Task { [weak self] in
			do {
				while let chunk = try await stream.receive() {
					guard await self?.consume(chunk) == true else { return }
				}
				await self?.close(error: DiscordIPCError.connectionClosed)
			} catch {
				await self?.close(error: error)
			}
		}
	}

	/// Handles every complete frame and returns false once the connection is closed.
	private func consume(_ chunk: Data) async -> Bool {
		guard !isClosed else { return false }
		buffer.append(chunk)
		do {
			while !isClosed,
				let frame = try DiscordIPCFrameCodec.decode(
					from: &buffer,
					maximumPayloadBytes: maximumPayloadBytes
				)
			{
				await handle(frame)
			}
		} catch {
			close(error: error)
		}
		return !isClosed
	}

	private func handle(_ frame: DiscordIPCFrame) async {
		switch frame.opcode {
		case .frame:
			handleJSON(frame.payload)
		case .ping:
			do {
				let pong = try DiscordIPCFrameCodec.encode(
					DiscordIPCFrame(opcode: .pong, payload: frame.payload),
					maximumPayloadBytes: maximumPayloadBytes
				)
				try await send(pong)
			} catch {
				close(error: error)
			}
		case .close:
			close(error: DiscordIPCError.connectionClosed)
		case .handshake, .pong:
			break
		}
	}

	/// Ignores payloads that are not objects and fields of an unexpected type, so a stray message
	/// never drops the connection. Only malformed JSON closes it.
	private func handleJSON(_ payload: Data) {
		do {
			guard
				let object = try JSONSerialization.jsonObject(with: payload) as? [String: Any],
				let name = object["evt"] as? String
			else { return }
			switch name {
			case "READY":
				completeHandshake()
			case "ERROR":
				let data = object["data"] as? [String: Any]
				let code = data?["code"] as? Int ?? 0
				let message = data?["message"] as? String ?? "Discord refused the command"
				if handshakeContinuation != nil {
					close(error: DiscordIPCError.discordError(code: code, message: message))
				} else {
					reportProtocolError("Discord reported error \(code): \(message)")
				}
			default:
				break
			}
		} catch {
			close(error: DiscordIPCError.invalidMessage)
		}
	}

	private func completeHandshake() {
		handshakeTimer?.cancel()
		handshakeTimer = nil
		isReady = true
		let continuation = handshakeContinuation
		handshakeContinuation = nil
		continuation?.resume()
	}

	private func startHandshakeTimer() {
		let clock = clock
		let timeout = handshakeTimeout
		handshakeTimer = Task { [weak self] in
			do {
				try await clock.sleep(for: timeout)
			} catch {
				return
			}
			await self?.handshakeDidTimeOut()
		}
	}

	private func handshakeDidTimeOut() {
		guard handshakeContinuation != nil else { return }
		close(error: DiscordIPCError.handshakeTimedOut)
	}

	/// Sends a frame after the handshake and closes the connection if Discord stops reading.
	private func send(_ frame: Data) async throws {
		guard !isClosed, let stream else { throw DiscordIPCError.connectionClosed }
		let stallTimer = Task { [weak self, clock] in
			do {
				try await clock.sleep(for: Self.writeStallTimeout)
			} catch {
				return
			}
			await self?.close(error: DiscordIPCError.writeFailed(ETIMEDOUT))
		}
		defer { stallTimer.cancel() }
		do {
			try await stream.send(frame)
		} catch {
			close(error: error)
			// The reason the connection closed explains more than the cancelled write does.
			throw closeReason ?? error
		}
	}

	private func close(error: (any Error)?) {
		guard !isClosed else { return }
		let reason = error ?? DiscordIPCError.connectionClosed
		closeReason = reason
		isReady = false
		handshakeTimer?.cancel()
		handshakeTimer = nil
		buffer.removeAll(keepingCapacity: false)

		let handshake = handshakeContinuation
		handshakeContinuation = nil
		handshake?.resume(throwing: reason)

		let waiters = disconnectContinuations
		disconnectContinuations.removeAll()
		for waiter in waiters {
			waiter.resume()
		}

		stream?.cancel()
		stream = nil
	}

	private static func handshakeFrame(
		clientID: String,
		maximumPayloadBytes: Int
	) throws -> Data {
		let payload = try JSONEncoder().encode(Handshake(v: 1, clientID: clientID))
		return try DiscordIPCFrameCodec.encode(
			DiscordIPCFrame(opcode: .handshake, payload: payload),
			maximumPayloadBytes: maximumPayloadBytes
		)
	}

	static func activityFrame(
		_ activity: DiscordIPCActivity?,
		pid: Int32,
		maximumPayloadBytes: Int
	) throws -> Data {
		let command = SetActivityCommand(
			cmd: "SET_ACTIVITY",
			args: SetActivityArguments(pid: pid, activity: activity),
			nonce: UUID().uuidString
		)
		let payload = try JSONEncoder().encode(command)
		return try DiscordIPCFrameCodec.encode(
			DiscordIPCFrame(opcode: .frame, payload: payload),
			maximumPayloadBytes: maximumPayloadBytes
		)
	}
}

private struct Handshake: Encodable {
	let v: Int
	let clientID: String

	private enum CodingKeys: String, CodingKey {
		case v
		case clientID = "client_id"
	}
}

private struct SetActivityCommand: Encodable {
	let cmd: String
	let args: SetActivityArguments
	let nonce: String
}

private struct SetActivityArguments: Encodable {
	let pid: Int32
	let activity: DiscordIPCActivity?

	// Discord clears presence only when `activity` is present and null.
	func encode(to encoder: Encoder) throws {
		var container = encoder.container(keyedBy: CodingKeys.self)
		try container.encode(pid, forKey: .pid)
		if let activity {
			try container.encode(activity, forKey: .activity)
		} else {
			try container.encodeNil(forKey: .activity)
		}
	}

	private enum CodingKeys: String, CodingKey {
		case pid
		case activity
	}
}

/// Discord's socket directories and names. These belong to the upstream protocol.
enum DiscordIPCSocket {
	static let namePrefix = "discord-ipc-"
	static let indices = 0...9

	static func candidateURLs(
		environment: [String: String] = ProcessInfo.processInfo.environment
	) -> [URL] {
		let directories =
			["XDG_RUNTIME_DIR", "TMPDIR", "TMP", "TEMP"]
			.compactMap { environment[$0] }
			.filter { !$0.isEmpty } + ["/tmp"]

		var seen = Set<String>()
		var urls: [URL] = []
		for directory in directories {
			let base = URL(filePath: directory, directoryHint: .isDirectory)
			for index in indices {
				let url = base.appending(path: "\(namePrefix)\(index)")
				if seen.insert(url.path).inserted {
					urls.append(url)
				}
			}
		}
		return urls
	}
}
