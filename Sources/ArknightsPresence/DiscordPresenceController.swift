// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation

/// Derives Discord presence from the game session and the user's preference.
///
/// This type holds no connection state. It maps lifecycle activity to an intent and leaves the
/// transport, retries, and stale-result checks to `DiscordPresenceSession`.
@MainActor
package final class DiscordPresenceController {
	private let lifecycle: LauncherLifecycleStore
	private let preferences: LauncherPreferencesController
	private let activeGame: @MainActor () -> Game
	private let region: @MainActor () -> GameRegion
	private let endfieldServer: @MainActor () -> EndfieldServer
	private let session: DiscordPresenceSession
	private let slot = TaskSlot()
	private var observedSessionID: UUID?
	private var sessionStartedAt: Date?

	package init(
		lifecycle: LauncherLifecycleStore,
		preferences: LauncherPreferencesController,
		log: LauncherLog,
		activeGame: @escaping @MainActor () -> Game = { .arknights },
		region: @escaping @MainActor () -> GameRegion,
		endfieldServer: @escaping @MainActor () -> EndfieldServer = { .global }
	) {
		self.lifecycle = lifecycle
		self.preferences = preferences
		self.activeGame = activeGame
		self.region = region
		self.endfieldServer = endfieldServer
		session = DiscordPresenceSession(
			clientID: AppConstants.Presence.discordApplicationID,
			log: log,
			makeTransport: {
				DiscordIPCConnection(
					maximumPayloadBytes: AppConstants.Presence.messageMaximumBytes,
					handshakeTimeout: AppConstants.Presence.handshakeTimeout,
					reportProtocolError: {
						log.warning(.presence, "protocol-error", ["message": $0])
					}
				)
			}
		)
	}

	package func activityDidChange() {
		let activity = lifecycle.activity
		trackSession(activity)

		guard preferences.showsDiscordPresence else {
			apply(.disabled)
			return
		}
		guard
			activity.isGameProcessRunning,
			let sessionID = activity.activeGameSessionID,
			let startedAt = sessionStartedAt
		else {
			apply(.idle)
			return
		}
		apply(.playing(makeRequest(sessionID: sessionID, startedAt: startedAt)))
	}

	private func makeRequest(sessionID: UUID, startedAt: Date) -> DiscordPresenceRequest {
		switch activeGame() {
		case .arknights:
			DiscordPresenceRequest(
				sessionID: sessionID,
				clientID: AppConstants.Presence.discordApplicationID,
				gameTitle: "Arknights",
				regionName: Self.regionName(region()),
				startedAt: startedAt
			)
		case .endfield:
			DiscordPresenceRequest(
				sessionID: sessionID,
				clientID: AppConstants.Presence.endfieldDiscordApplicationID,
				gameTitle: "Arknights: Endfield",
				regionName: endfieldServer().displayName,
				startedAt: startedAt
			)
		}
	}

	private func trackSession(_ activity: LauncherActivity) {
		guard activity.isGameProcessRunning, let sessionID = activity.activeGameSessionID else {
			observedSessionID = nil
			sessionStartedAt = nil
			return
		}
		guard observedSessionID != sessionID else { return }
		observedSessionID = sessionID
		sessionStartedAt = Date()
	}

	private func apply(_ intent: DiscordPresenceIntent) {
		slot.replace { [session] _ in
			await session.apply(intent)
		}
	}

	private static func regionName(_ region: GameRegion) -> String {
		switch region {
		case .taiwan: "Taiwan"
		default: region.displayName
		}
	}
}
