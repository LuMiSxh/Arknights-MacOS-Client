// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation

protocol DiscordIPCTransport: Sendable {
	func connect(clientID: String) async throws
	func setActivity(_ activity: DiscordIPCActivity?, pid: Int32) async throws
	func waitForDisconnect() async
	func disconnect() async
}

extension DiscordIPCConnection: DiscordIPCTransport {}

enum DiscordPresenceState: Equatable, Sendable {
	case disabled
	case idle
	case connecting
	case active(sessionID: UUID)
	case reconnecting
}

struct DiscordPresenceRequest: Equatable, Sendable {
	let sessionID: UUID
	let regionName: String
	let startedAt: Date
}

enum DiscordPresenceIntent: Equatable, Sendable {
	case disabled
	case idle
	case playing(DiscordPresenceRequest)
}

/// Owns the Discord IPC connection and rejects results from replaced sessions.
///
/// Every transition takes a generation token before it suspends. A newer intent increments the
/// token, so a slow connection from an older game session cannot publish or clear newer presence.
actor DiscordPresenceSession {
	private(set) var state: DiscordPresenceState = .idle

	private let clientID: String
	private let processIdentifier: Int32
	private let log: LauncherLog
	private let clock: any Clock<Duration>
	private let makeTransport: @Sendable () -> any DiscordIPCTransport
	private let initialBackoff: Duration
	private let maximumBackoff: Duration

	private var desired: DiscordPresenceRequest?
	private var connection: (any DiscordIPCTransport)?
	private var monitorTask: Task<Void, Never>?
	private var generation: UInt64 = 0

	init(
		clientID: String,
		processIdentifier: Int32 = ProcessInfo.processInfo.processIdentifier,
		log: LauncherLog,
		clock: any Clock<Duration> = ContinuousClock(),
		initialBackoff: Duration = AppConstants.Presence.initialRetryBackoff,
		maximumBackoff: Duration = AppConstants.Presence.maximumRetryBackoff,
		makeTransport: @escaping @Sendable () -> any DiscordIPCTransport
	) {
		self.clientID = clientID
		self.processIdentifier = processIdentifier
		self.log = log
		self.clock = clock
		self.initialBackoff = initialBackoff
		self.maximumBackoff = maximumBackoff
		self.makeTransport = makeTransport
	}

	func apply(_ intent: DiscordPresenceIntent) async {
		// A replaced task must not reach the actor after its newer intent.
		guard !Task.isCancelled else { return }
		generation &+= 1
		let token = generation
		monitorTask?.cancel()
		monitorTask = nil

		switch intent {
		case .disabled:
			desired = nil
			await clear(token: token, endingState: .disabled)
		case .idle:
			desired = nil
			await clear(token: token, endingState: .idle)
		case .playing(let request):
			desired = request
			if let connection {
				if await present(request, over: connection, token: token) { return }
				await keepConnecting(token: token, after: initialBackoff)
			} else {
				state = .connecting
				await keepConnecting(token: token, after: nil)
			}
		}
	}

	/// Returns whether Discord took the activity.
	private func present(
		_ request: DiscordPresenceRequest,
		over connection: any DiscordIPCTransport,
		token: UInt64
	) async -> Bool {
		let activity = DiscordIPCActivity(
			details: "Playing Arknights",
			state: request.regionName,
			timestamps: DiscordIPCTimestamps(
				start: Int64((request.startedAt.timeIntervalSince1970 * 1_000).rounded())
			),
			assets: DiscordIPCAssets(
				smallImage: SupportLinks.applicationIcon.absoluteString,
				largeImage: nil,
				smallText: "Arknights macOS Client",
				largeText: "Arknights"
			),
			buttons: [
				DiscordIPCButton(
					label: "Website",
					url: SupportLinks.documentationRoot.absoluteString
				)
			]
		)
		do {
			try await connection.setActivity(activity, pid: processIdentifier)
			if token == generation {
				state = .active(sessionID: request.sessionID)
				monitor(connection, token: token)
			}
			return true
		} catch {
			log.warning(.presence, "update-failed", error: error)
			guard token == generation else { return false }
			self.connection = nil
			state = .reconnecting
			await connection.disconnect()
			return false
		}
	}

	private func clear(token: UInt64, endingState: DiscordPresenceState) async {
		let existing = connection
		connection = nil
		if let existing {
			do {
				try await existing.setActivity(nil, pid: processIdentifier)
			} catch {
				log.warning(.presence, "clear-failed", error: error)
			}
			await existing.disconnect()
		}
		guard token == generation else { return }
		state = endingState
	}

	// Retries without a limit: Discord sends no event when it starts, and its own RPC library
	// retries the same way. A nil `delay` makes the first attempt at once.
	private func keepConnecting(token: UInt64, after delay: Duration?) async {
		var delay = delay
		var attempt = 0
		while token == generation, !Task.isCancelled, let request = desired {
			if let delay {
				do {
					try await clock.sleep(for: delay, tolerance: delay / 10)
				} catch {
					break
				}
				guard token == generation, !Task.isCancelled else { break }
			}
			delay = delay.map { min($0 * 2, maximumBackoff) } ?? initialBackoff
			attempt += 1
			let transport = makeTransport()
			do {
				try await transport.connect(clientID: clientID)
			} catch {
				await transport.disconnect()
				log.debug(
					.presence, "connect-failed",
					["attempt": attempt, "error": logFields(for: error).id])
				if attempt == 1, token == generation, !Task.isCancelled {
					log.warning(.presence, "unavailable", error: error)
				}
				continue
			}
			guard token == generation, !Task.isCancelled else {
				await transport.disconnect()
				break
			}
			connection = transport
			if await present(request, over: transport, token: token) {
				log.info(.presence, "connected")
				return
			}
		}
		if token == generation { state = .idle }
	}

	private func monitor(_ connection: any DiscordIPCTransport, token: UInt64) {
		monitorTask = Task { [weak self] in
			await connection.waitForDisconnect()
			await self?.connectionDidClose(token: token)
		}
	}

	private func connectionDidClose(token: UInt64) async {
		guard token == generation, connection != nil else { return }
		connection = nil
		state = .reconnecting
		log.info(.presence, "disconnected")
		await keepConnecting(token: token, after: initialBackoff)
	}
}
