// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsLauncherUI

@MainActor
struct LauncherStartupCoverTests {
	@Test
	func slowGameFilesKeepNeitherTheCoverNorClaimAMissingGame() async throws {
		let installer = ControllableInstaller(holdsCleanup: true)
		let model = makeModel(
			api: ConfigurationRefreshAPI(outcomes: [.success, .success]),
			installer: installer,
			prepareStorage: { paths in
				let fileManager = FileManager.default
				let game = paths.gameInstall(for: .global)
				try? fileManager.createDirectory(at: game, withIntermediateDirectories: true)
				try? Data().write(to: game.appending(path: "Arknights.exe"))
				try? Data().write(
					to: game.appending(path: AppConstants.Game.installedStateFileName))
			}
		)
		let root = model.paths.applicationSupportRoot
		defer { try? FileManager.default.removeItem(at: root) }  // best effort: test storage

		await installer.waitForHeldCleanup()
		await waitForCondition { model.customization.hasCompletedInitialArtworkLoad }

		let primaryAction = LauncherPrimaryActionPresentation(
			installation: model.arknights.installation,
			gameSession: model.arknights.gameSession,
			intelTranslation: model.intelTranslation,
			runtimeSelection: model.runtimeSelection,
			lifecycle: model.lifecycle,
			installOrUpdate: {}, cancelDownload: {}, installRuntime: {}, launch: {},
			stopGame: {})
		#expect(primaryAction.kind == .checking)
		#expect(primaryAction.isDisabled)
		#expect(model.lifecycle.activity == .maintaining(.migratingStorage))

		await installer.releaseCleanup()
		#expect(await model.waitForStartup())
	}
}
