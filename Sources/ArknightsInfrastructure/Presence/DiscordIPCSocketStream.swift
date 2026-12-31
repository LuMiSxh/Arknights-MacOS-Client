// SPDX-License-Identifier: MPL-2.0

import Foundation
import Network

/// The byte stream to Discord. Unit tests replace it because their sandbox denies sockets.
protocol DiscordIPCStream: Sendable {
	/// Returns nil at the end of the stream.
	func receive() async throws -> Data?
	// Stays on the caller's actor until the bytes are queued, so frames keep their call order.
	nonisolated(nonsending) func send(_ data: Data) async throws
	/// Closes the stream and fails every pending `receive` and `send`.
	func cancel()
}

/// A Network.framework connection to one of Discord's Unix sockets.
struct DiscordIPCSocketStream: DiscordIPCStream {
	private static let queue = DispatchQueue(label: "com.lumisxh.arknights-client.discord-ipc")

	private let connection: NWConnection

	/// Opens the first candidate that accepts a connection.
	static func open(firstOf urls: [URL]) async throws -> DiscordIPCSocketStream {
		// Network.framework traps on a path that does not fit `sockaddr_un`.
		let pathCapacity = MemoryLayout.size(ofValue: sockaddr_un().sun_path)
		for url in urls
		where url.path.utf8.count < pathCapacity && FileManager.default.fileExists(atPath: url.path)
		{
			try Task.checkCancellation()
			let connection = NWConnection(to: .unix(path: url.path), using: .tcp)
			if await becomesReady(connection) {
				return DiscordIPCSocketStream(connection: connection)
			}
			connection.cancel()
		}
		try Task.checkCancellation()
		throw DiscordIPCError.socketUnavailable
	}

	/// Returns false when the socket refuses the connection or the task is cancelled.
	private static func becomesReady(_ connection: NWConnection) async -> Bool {
		let (states, continuation) = AsyncStream.makeStream(
			of: NWConnection.State.self, bufferingPolicy: .bufferingNewest(1))
		connection.stateUpdateHandler = { continuation.yield($0) }
		connection.start(queue: queue)
		for await state in states {
			switch state {
			case .ready:
				return true
			// A refused or missing Unix socket only ever waits; it never fails.
			case .waiting, .failed, .cancelled:
				return false
			case .setup, .preparing:
				continue
			@unknown default:
				continue
			}
		}
		return false
	}

	func receive() async throws -> Data? {
		try await withCheckedThrowingContinuation { continuation in
			connection.receive(minimumIncompleteLength: 1, maximumLength: 4_096) {
				data, _, _, error in
				if let data, !data.isEmpty {
					continuation.resume(returning: data)
				} else if let error {
					continuation.resume(
						throwing: DiscordIPCError.readFailed(Self.posixCode(error)))
				} else {
					continuation.resume(returning: nil)
				}
			}
		}
	}

	nonisolated(nonsending) func send(_ data: Data) async throws {
		try await withCheckedThrowingContinuation {
			(continuation: CheckedContinuation<Void, any Error>) in
			connection.send(
				content: data,
				completion: .contentProcessed { error in
					if let error {
						continuation.resume(
							throwing: DiscordIPCError.writeFailed(Self.posixCode(error)))
					} else {
						continuation.resume()
					}
				})
		}
	}

	func cancel() {
		connection.cancel()
	}

	private static func posixCode(_ error: NWError) -> Int32 {
		if case .posix(let code) = error { code.rawValue } else { EIO }
	}
}
