// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameInstallation
import ArknightsGameRuntime
import ArknightsOnboarding
import Foundation

extension LauncherViewModel {
	/// Composes the launcher with its production services. The application target calls this.
	package convenience init(
		paths: AppPaths,
		preferences: LauncherPreferencesStore,
		arguments: [String],
		isOptionKeyPressed: Bool = false
	) {
		self.init(
			api: LauncherAPI(),
			paths: paths,
			preferences: preferences,
			arguments: arguments,
			isOptionKeyPressed: isOptionKeyPressed
		)
	}

	// Launch arguments that shape the startup sequence. A retry after a storage failure reuses them.
	struct StartupOptions: Sendable {
		var installOnLaunch = false
		var launchAfterInstall = false
		var launchOnStart = false

		init() {}

		init(arguments: [String]) {
			launchAfterInstall = arguments.contains("--install-and-launch")
			installOnLaunch = arguments.contains("--install") || launchAfterInstall
			launchOnStart = arguments.contains("--launch")
		}
	}

	// Only a storage failure stops the sequence; other startup work runs after the layout check.
	func beginStartup() {
		storageMigrationFailureID = nil
		// Startup runs from idle. Without a lease the check still runs.
		let activityLease = lifecycle.begin(.maintaining(.migratingStorage))
		lifecycle.setStatus(.migratingStorage)
		// The check costs one marker read, so it runs before the first task turn: the main actor
		// is busy composing the window until then.
		StartupTimeline.shared.beginStep("storage check")
		let layout = Result { try LayoutMarker.ensure(paths: paths) }
		StartupTimeline.shared.endStep("storage check")
		// The hero and theme restore overlaps the window composition instead of waiting behind
		// the rest of startup.
		let artworkRestore = layout.map { startInitialArtworkRestore() }
		// A failed storage check never reads the installed state, so nothing is pending then.
		arknights.installation.isAwaitingInstalledState = (try? layout.get()) != nil
		startupTask = Task {
			let initialArtwork: Task<Void, Never>
			switch artworkRestore {
			case .success(let restore):
				initialArtwork = restore
			case .failure(let failure):
				if let activityLease { lifecycle.end(activityLease) }
				presentStorageMigrationFailure(failure)
				windowController.completeHeadlessStartup(launched: false)
				customization.markInitialArtworkLoadComplete()
				return false
			}
			// Installs written before the cleanup existed remove their stale bundles once here,
			// under the storage-migration activity, so a game update is not required first.
			StartupTimeline.shared.beginStep("game file cleanup")
			await arknights.installation.migrateObsoleteGameFiles()
			StartupTimeline.shared.endStep("game file cleanup")
			// No runtime install can start while the startup lease is held.
			StartupTimeline.shared.beginStep("runtime staging cleanup")
			await RuntimeInstaller.removeStaleStaging(paths: paths, log: log)
			StartupTimeline.shared.endStep("runtime staging cleanup")
			if let activityLease { lifecycle.end(activityLease) }
			StartupTimeline.shared.beginStep("runtime refresh")
			arknights.gameSession.refreshRuntime()
			StartupTimeline.shared.endStep("runtime refresh")
			return await runStartupWork(initialArtwork: initialArtwork)
		}
	}

	// The restore lifts the startup cover itself: the startup work behind it waits for the game
	// drive, which can take long to wake up.
	private func startInitialArtworkRestore() -> Task<Void, Never> {
		StartupTimeline.shared.beginStep("initial artwork")
		let region = arknights.installation.region
		return Task { [customization] in
			await customization.restoreInitialArtwork(for: region)
			StartupTimeline.shared.endStep("initial artwork")
			customization.markInitialArtworkLoadComplete()
		}
	}

	@discardableResult
	func retryStorageMigration(failureID: UUID) -> Bool {
		guard storageMigrationFailureID == failureID,
			lifecycle.state.presentation.failure?.id == failureID,
			lifecycle.canBeginExclusiveActivity,
			lifecycle.consumeFailure(id: failureID) != nil
		else { return false }
		log.info(
			.app, "recovery-selected",
			["action": "retry", "operation": "storage-migration"])
		beginStartup()
		return true
	}

	private func presentStorageMigrationFailure(_ error: any Error) {
		let diagnostic = launcherDiagnosticDescription(for: error)
		let launcherError = LauncherError.storageMigrationFailed(diagnostic)
		let failure = LauncherFailurePresentation(
			id: UUID(),
			message: launcherUserMessage(for: launcherError),
			code: .dataMigrationFailed,
			context: SupportContext(operation: .launcher, region: nil),
			actions: [.retry, .openTroubleshooting, .reportProblem],
			blocksGameLaunch: true
		)
		lifecycle.setStatus(.ready, clearsFailure: false)
		storageMigrationFailureID = failure.id
		lifecycle.presentFailure(
			failure,
			diagnostic: "Application storage migration: \(launcherError.diagnosticDescription)")
	}

	private func runStartupWork(initialArtwork: Task<Void, Never>) async -> Bool {
		await initialArtwork.value

		StartupTimeline.shared.beginStep("custom app icon")
		_ = await customization.loadCustomAppIcon()
		StartupTimeline.shared.endStep("custom app icon")

		StartupTimeline.shared.beginStep("installed state")
		await arknights.installation.updateInstalledState().value
		StartupTimeline.shared.endStep("installed state")

		StartupTimeline.shared.beginStep("intel translation")
		_ = await intelTranslation.refreshAvailability()
		StartupTimeline.shared.endStep("intel translation")

		StartupTimeline.shared.beginStep("metadata refresh")
		let refreshTask = refreshController.startRefresh()
		await refreshTask.value
		StartupTimeline.shared.endStep("metadata refresh")

		if settings.automaticallyChecksLauncherUpdates {
			StartupTimeline.shared.beginStep("launcher update probe")
			_ = await communication.checkLauncherUpdates(presentUpdate: true).value
			StartupTimeline.shared.endStep("launcher update probe")
		}
		var announcementTask: Task<Void, Never>?
		if settings.announcementsEnabled {
			StartupTimeline.shared.beginStep("announcements")
			announcementTask = communication.checkAnnouncements(isEnabled: true)
			StartupTimeline.shared.endStep("announcements")
		}
		if windowController.isHeadlessStartupInProgress {
			if let announcementTask {
				await announcementTask.value
			}
			// Opening the launcher or cancelling the auto-launch during the wait ends headless
			// startup, and then nothing may start.
			if !windowController.isHeadlessStartupInProgress {
				StartupTimeline.shared.mark("headless auto-launch cancelled")
			} else if hasPendingExternalLaunch || arknights.gameSession.isLaunchPendingOrActive {
				windowController.markExternalHeadlessLaunchStarted()
			} else if canSkipLauncherOnStartup() {
				StartupTimeline.shared.beginStep("launch request")
				arknights.gameSession.launch()
				StartupTimeline.shared.endStep("launch request")
				windowController.completeHeadlessStartup(
					launched: arknights.gameSession.isLaunchPendingOrActive)
			} else {
				windowController.completeHeadlessStartup(launched: false)
			}
		} else if startupOptions.launchOnStart {
			StartupTimeline.shared.beginStep("launch request")
			launch()
			StartupTimeline.shared.endStep("launch request")
		} else if startupOptions.installOnLaunch, arknights.installation.canInstall {
			StartupTimeline.shared.beginStep("installation request")
			arknights.installation.startInstallation(
				launchAfterCompletion: startupOptions.launchAfterInstall)
			StartupTimeline.shared.endStep("installation request")
		}
		// Prefixes left stale by an earlier runtime update migrate in the background.
		StartupTimeline.shared.beginStep("prefix refresh request")
		environmentRefresh.requestRefresh()
		StartupTimeline.shared.endStep("prefix refresh request")
		StartupTimeline.shared.mark("startup work done")
		return true
	}

	func canSkipLauncherOnStartup() -> Bool {
		let region = arknights.installation.region
		let needsOnboarding = OnboardingProgressStore(defaults: preferences.defaults)
			.needsOnboarding
		return !needsOnboarding
			&& lifecycle.state.presentation.failure == nil
			&& !communication.shouldShowLauncherUpdateButton
			&& !communication.launcherUpdateUserDriver.isPresented
			&& communication.popup == nil
			&& arknights.installation.isInstalled
			&& !arknights.installation.isGameUpdateAvailable
			&& arknights.gameSession.canLaunch
			&& !Self.shouldPresentACEWarning(
				for: region,
				acknowledged: preferences.hasAcknowledgedACEWarning(for: region)
			)
	}
}
