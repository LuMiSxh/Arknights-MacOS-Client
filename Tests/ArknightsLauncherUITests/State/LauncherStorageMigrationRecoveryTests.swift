// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation
import Testing

@testable import ArknightsLauncherUI

@MainActor
struct LauncherStorageMigrationRecoveryTests {
	@Test
	func aFutureLayoutVersionStopsStartupReleasesTheActivityGateAndOffersRetry() async throws {
		let model = makeModel(
			api: ConfigurationRefreshAPI(outcomes: [.success, .success]),
			installer: ControllableInstaller(),
			prepareStorage: { paths in
				let fileManager = FileManager.default
				try? fileManager.createDirectory(
					at: paths.applicationSupportRoot, withIntermediateDirectories: true)
				try? Data(#"{"schemaVersion":99}"#.utf8).write(to: paths.layoutFile)
			}
		)

		#expect(await model.waitForStartup() == false)

		#expect(model.lifecycle.activity == .idle)
		#expect(!model.arknights.installation.isAwaitingInstalledState)
		let failure = try #require(model.lifecycle.state.presentation.failure)
		#expect(failure.code == .dataMigrationFailed)
		#expect(failure.blocksGameLaunch)
		#expect(failure.actions == [.retry, .openTroubleshooting, .reportProblem])
		#expect(model.lifecycle.state.presentation.status != .migratingStorage)
	}
}
