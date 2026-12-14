// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameInstallation
import ArknightsGameRuntime
import Foundation
import Observation

/// The Arknights: Endfield side of the launcher: split-ZIP/patch installation, ARM64 KosmicKrisp
/// game session, and Endfield-only preferences. Peer of `ArknightsGame`.
@MainActor
@Observable
package final class EndfieldGame {
	package let installation: EndfieldInstallationController
	package let gameSession: EndfieldSessionController
	package let playtimeStatistics: EndfieldPlaytimeStatisticsController
	package let preferences: EndfieldPreferences

	init(
		installation: EndfieldInstallationController,
		gameSession: EndfieldSessionController,
		playtimeStatistics: EndfieldPlaytimeStatisticsController,
		preferences: EndfieldPreferences
	) {
		self.installation = installation
		self.gameSession = gameSession
		self.playtimeStatistics = playtimeStatistics
		self.preferences = preferences
	}
}

extension EndfieldGame: ActiveGameContext {
	var downloadProgress: DownloadProgress? {
		guard let progress = installation.progress else { return nil }
		return DownloadProgress(
			downloadedBytes: progress.downloadedBytes,
			totalBytes: progress.totalDownloadBytes,
			completedFiles: progress.completedParts
		)
	}

	var publisherName: String { installation.server.publisherName }
	var publisherContactURL: URL {
		switch installation.server {
		case .global: URL(string: "https://www.gryphline.com/en-us/contacts")!
		case .china, .chinaBilibili: URL(string: "https://user.hypergryph.com/support")!
		}
	}

	func rebuildGameEnvironment() { gameSession.forcePrefixMigration() }
	func deleteGameEnvironment() { gameSession.deleteWinePrefix() }
}
