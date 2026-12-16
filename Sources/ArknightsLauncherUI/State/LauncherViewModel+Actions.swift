// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameInstallation
import ArknightsGameRuntime
import Foundation

// Production action bodies live here and never branch on developer mode; debug builds
// substitute `SimulatedLauncherActions`.
extension LauncherViewModel: LauncherActions {
	var isDeveloperMode: Bool {
		#if DEBUG
			developerSimulation != nil
		#else
			false
		#endif
	}

	var isOnboardingPreview: Bool {
		#if DEBUG
			developerSimulation?.onboardingPreview == true
		#else
			false
		#endif
	}

	var isRequiredOnboardingPreview: Bool {
		#if DEBUG
			developerSimulation?.onboardingRequired == true
		#else
			false
		#endif
	}

	/// The actions views call. Simulated while a developer simulation runs (debug builds only).
	package var actions: any LauncherActions {
		#if DEBUG
			if developerSimulation != nil { return SimulatedLauncherActions(model: self) }
		#endif
		return self
	}

	static func shouldPresentACEWarning(for region: GameRegion, acknowledged: Bool) -> Bool {
		region.requiresACEWarning && !acknowledged
	}

	/// True when onboarding may auto-start. A developer simulation that is not an onboarding
	/// preview stays out of the way.
	var canStartOnboarding: Bool {
		#if DEBUG
			if isDeveloperMode { return isOnboardingPreview }
		#endif
		return true
	}

	/// True when onboarding must re-read the installed state from disk first. A developer
	/// simulation already holds the simulated state, so a refresh would overwrite it.
	var onboardingShouldRefreshInstalledState: Bool {
		!isDeveloperMode
	}

	// MARK: - Region

	package func selectRegion(_ newRegion: GameRegion) {
		_ = refreshController.selectRegion(newRegion)
	}

	// MARK: - Installation

	package func installOrUpdate() {
		arknights.installation.installOrUpdate()
	}

	package func repairGame() {
		arknights.installation.repairGame()
	}

	package func verifyGameFiles() {
		arknights.installation.verifyGameFiles()
	}

	package func cancelDownload() {
		arknights.installation.cancelDownload()
	}

	// MARK: - Update and announcement checks

	package func checkGameUpdates() {
		guard !isMigratingStorage else { return }
		refreshController.checkGameUpdates()
	}

	package func checkLauncherUpdates() {
		guard !isMigratingStorage else { return }
		communication.checkLauncherUpdates()
	}

	package func checkAnnouncements() {
		guard !isMigratingStorage else { return }
		communication.checkAnnouncements(isEnabled: settings.announcementsEnabled)
	}

	package func launcherUpdateCheckForOnboarding() async -> LauncherUpdateCheckOutcome {
		guard await waitForStartup() else { return .failed }
		return await communication.launcherUpdateCheckForOnboarding()
	}

	package func openLauncherUpdate() {
		communication.openLauncherUpdate()
	}

	package func refreshIntelTranslationForUI(force: Bool) async -> IntelTranslationState {
		await intelTranslation.refreshAvailability(force: force)
	}

	// MARK: - Launching and stopping

	package func launch() {
		let region = arknights.installation.region
		if Self.shouldPresentACEWarning(
			for: region,
			acknowledged: preferences.hasAcknowledgedACEWarning(for: region)
		) {
			arknights.pendingACEWarningRegion = region
			return
		}
		arknights.gameSession.launch()
	}

	package func confirmACEWarningAndLaunch() {
		guard let region = arknights.pendingACEWarningRegion else { return }
		guard arknights.installation.region == region, region.requiresACEWarning else {
			arknights.pendingACEWarningRegion = nil
			return
		}
		preferences.markACEWarningAcknowledged(for: region)
		arknights.pendingACEWarningRegion = nil
		arknights.gameSession.launch()
	}

	package func cancelACEWarning() {
		arknights.pendingACEWarningRegion = nil
	}

	package func stopGame() {
		arknights.gameSession.stopGame()
	}

	package func stopGameForApplicationTermination() {
		environmentRefresh.cancelForApplicationTermination()
		arknights.gameSession.stopGameForApplicationTermination()
	}

	package func launchFromDock(region: GameRegion) async -> Bool {
		hasPendingExternalLaunch = true
		defer { hasPendingExternalLaunch = false }
		// A reminder can open the launcher cold, before startup and its first refresh finish.
		guard await waitForStartup() else { return false }
		await refreshController.waitForCurrentRefresh()
		guard canRequestDockLaunch else { return false }
		await arknights.installation.updateInstalledState().value
		guard canRequestDockLaunch, arknights.installation.isRegionInstalled(region) else {
			return false
		}
		if arknights.installation.region != region {
			guard refreshController.selectRegion(region) else { return false }
			await refreshController.waitForCurrentRefresh()
		}
		guard
			arknights.installation.region == region,
			arknights.installation.isInstalled,
			!arknights.installation.isGameUpdateAvailable,
			arknights.gameSession.canLaunch
		else { return false }
		launch()
		let started = arknights.gameSession.isLaunchPendingOrActive
		if started, !windowController.isMainWindowVisible {
			windowController.markExternalHeadlessLaunchStarted()
		}
		return started
	}

	// MARK: - Files and settings

	package func chooseInstallDirectory() {
		arknights.installation.chooseInstallDirectory()
	}

	package func locateExistingInstallation() {
		arknights.installation.locateExistingInstallation()
	}

	package func resetAllLauncherSettings() {
		guard lifecycle.activity == .idle,
			settings.resetToDefaults(canModifyLaunchOptions: !arknights.gameSession.isGameActive)
		else {
			return
		}
		log.info(.settings, "reset")
	}

	package func uninstallGame() {
		arknights.installation.uninstallGame()
	}

	package func resetArtwork() {
		customization.resetArtwork(
			isDownloading: arknights.installation.isDownloading,
			restartRefresh: { [weak refreshController] in
				refreshController?.startRefresh()
			}
		)
	}

	// MARK: - Runtime

	/// Downloads the pinned runtime of `lane` and refreshes discovery and the Intel translation
	/// preflight. A lane that is not the launcher's choice becomes the override when the download
	/// starts, so Home shows runtime setup instead of Play until the lane is installed.
	@discardableResult
	package func installRuntime(_ lane: RuntimeLane) async -> Bool {
		let previous = runtimeSelection.selectedLane
		do {
			try runtimeSelection.selectForDownload(lane: lane)
		} catch {
			log.error(.runtime, "lane-switch-failed", error: error)
			return false
		}
		if runtimeSelection.selectedLane != previous {
			arknights.gameSession.refreshRuntime()
			intelTranslation.runtimeLaneDidChange()
		}
		let installed = await runtimeSelection.install(lane: lane)
		if installed, runtimeSelection.selectedLane == lane {
			arknights.gameSession.refreshRuntime()
			intelTranslation.runtimeLaneDidChange()
			_ = await intelTranslation.refreshAvailability(force: true)
		}
		return installed
	}

	package func pauseRuntimeDownload() {
		runtimeSelection.pauseInstall()
	}

	@discardableResult
	package func selectRuntimeOverride(_ lane: RuntimeLane?) -> Bool {
		do {
			try runtimeSelection.select(override: lane)
			arknights.gameSession.refreshRuntime()
			intelTranslation.runtimeLaneDidChange()
			Task { [weak self] in
				_ = await self?.intelTranslation.refreshAvailability(force: true)
			}
			return true
		} catch {
			log.error(.runtime, "lane-switch-failed", error: error)
			return false
		}
	}

	@discardableResult
	package func removeOtherRuntime() async -> Bool {
		do {
			try await runtimeSelection.removeOtherLane()
			return true
		} catch {
			log.error(.runtime, "remove-other-failed", error: error)
			return false
		}
	}

	@discardableResult
	package func removeSelectedRuntime() async -> Bool {
		do {
			try await runtimeSelection.removeSelectedLane()
			arknights.gameSession.refreshRuntime()
			return true
		} catch {
			log.error(.runtime, "remove-failed", error: error)
			return false
		}
	}

	/// Starts the Home runtime action. It goes through `actions`, so a developer preview does
	/// not write the runtime selection to disk.
	package func installSelectedRuntime() {
		let lane = runtimeSelection.selectedLane
		runtimeInstallSlot.replace { [weak self] _ in
			guard let self else { return }
			_ = await actions.installRuntime(lane)
		}
	}

	// MARK: - Rosetta

	package func installRosetta() async -> IntelTranslationState {
		await intelTranslation.installRosetta()
	}
}
