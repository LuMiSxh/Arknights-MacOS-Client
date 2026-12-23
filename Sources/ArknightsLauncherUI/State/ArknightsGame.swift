// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameInstallation
import ArknightsGameRuntime
import ArknightsLauncherServices
import Foundation
import Observation

/// The Arknights side of the launcher: server installs, the game session, and the features that
/// only exist for Arknights. `LauncherViewModel` builds and wires it; the shell state (Wine
/// runtime, Intel translation, customization, communication) stays outside.
@MainActor
@Observable
package final class ArknightsGame {
	package let installation: InstallationController
	let gameSession: GameSessionController
	let storage: StorageMaintenanceController
	let playtimeStatistics: PlaytimeStatisticsController
	let preferences: ArknightsPreferences
	var pendingACEWarningRegion: GameRegion?

	init(
		installation: InstallationController,
		gameSession: GameSessionController,
		storage: StorageMaintenanceController,
		playtimeStatistics: PlaytimeStatisticsController,
		preferences: ArknightsPreferences
	) {
		self.installation = installation
		self.gameSession = gameSession
		self.storage = storage
		self.playtimeStatistics = playtimeStatistics
		self.preferences = preferences
	}
}

extension ArknightsGame: ActiveGameContext {
	var downloadProgress: DownloadProgress? { installation.progress }
	var publisherName: String { installation.region.publisherName }
	var publisherContactURL: URL { SupportLinks.contact(for: installation.region) }

	func rebuildGameEnvironment() { gameSession.forcePrefixMigration() }
	func deleteGameEnvironment() { gameSession.deleteWinePrefix() }
}
