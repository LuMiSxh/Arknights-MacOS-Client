// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsCore
@testable import ArknightsCustomization
@testable import ArknightsGameInstallation
@testable import ArknightsLauncherUI

@MainActor
struct LauncherViewModelConcurrencyTests {
	@Test
	func activeGameSessionRejectsInstallationAndGameFileMaintenance() async {
		let api = BlockingBrandingAPI()
		let installer = ControllableInstaller()
		let model = makeModel(api: api, installer: installer)
		await api.waitForBrandingRequest()
		model.lifecycle.simulateActivity(.runningGame(sessionID: UUID(), processIdentifier: 42))

		model.arknights.installation.repairGame()

		#expect(!model.arknights.installation.canInstall)
		#expect(!model.arknights.installation.canModifyGameFiles)
		#expect(model.arknights.gameSession.isGameActive)
		#expect(await installer.installationCount() == 0)
		await api.resolveBranding()
	}

	@Test
	func staleRefreshThatIgnoresCancellationDoesNotHideInstallationProgress() async throws {
		let api = BlockingBrandingAPI()
		let installer = ControllableInstaller()
		let model = makeModel(api: api, installer: installer)

		await api.waitForBrandingRequest()
		model.arknights.installation.installOrUpdate()
		await installer.waitForInstallationStart()
		await installer.sendProgress()

		#expect(model.arknights.installation.isDownloading)
		#expect(model.lifecycle.activity.isInstalling)
		#expect(model.arknights.installation.progress?.downloadedBytes == 50)

		await api.resolveBranding()
		await Task.yield()

		#expect(model.arknights.installation.isDownloading)
		#expect(model.lifecycle.activity.isInstalling)
		#expect(model.arknights.installation.progress?.downloadedBytes == 50)

		await installer.completeSuccessfully()
		await waitForDownloadToStop(model)
	}

	@Test
	func secondInstallIsRejectedUntilCancelledInstallerAcknowledgesCancellation() async throws {
		let api = BlockingBrandingAPI()
		let installer = ControllableInstaller()
		let model = makeModel(api: api, installer: installer)

		await api.waitForBrandingRequest()
		model.arknights.installation.installOrUpdate()
		await installer.waitForInstallationStart()

		model.arknights.installation.installOrUpdate()
		#expect(await installer.installationCount() == 1)

		model.arknights.installation.cancelDownload()
		await installer.waitForCancellationRequest()
		model.arknights.installation.installOrUpdate()
		#expect(await installer.installationCount() == 1)
		#expect(model.arknights.installation.isDownloading)

		await installer.acknowledgeCancellation()
		await waitForDownloadToStop(model)
		await api.resolveBranding()
	}

}
