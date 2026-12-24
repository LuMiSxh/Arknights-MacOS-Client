// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsCustomization
import ArknightsDesignSystem
import ArknightsGameInstallation
import ArknightsGameRuntime
import ArknightsInfrastructure
import ArknightsLauncherServices
import ArknightsOnboarding
import ArknightsPresence
import Foundation
import Observation

@MainActor
@Observable
package final class LauncherViewModel {
	package let lifecycle: LauncherLifecycleStore
	package let settings: LauncherPreferencesController
	package let arknights: ArknightsGame
	package let runtimeSelection: RuntimeSelectionController
	let environmentRefresh: GameEnvironmentRefreshController
	package let intelTranslation: IntelTranslationController
	let customization: CustomizationController
	package let communication: LauncherCommunicationController
	let refreshController: LauncherRefreshController
	let storageOverview: StorageOverviewController
	let discordPresence: DiscordPresenceController
	let reminders: ResetReminderController
	let downloadNotifier: DownloadFinishedNotifier
	package let screenshots: GameScreenshotController
	package let windowController: LauncherWindowController

	let presetCatalog: PresetCatalogService
	package let preferences: LauncherPreferencesStore
	let log: LauncherLog
	package let launcherIconManager: LauncherIconManager
	#if DEBUG
		let api: any LauncherAPIProviding
	#endif

	#if DEBUG
		package var developerAccessibilityMusicTitle: String?
		var developerSimulation: DeveloperSimulationState?
	#endif
	package internal(set) var isSavingDiagnostics = false
	let paths: AppPaths
	/// The single owner of `runtime-selection.json`; every writer shares it.
	let selectionStore: RuntimeSelectionStore
	@ObservationIgnored var startupTask: Task<Bool, Never>?
	@ObservationIgnored var startupOptions = StartupOptions()
	@ObservationIgnored var hasPendingExternalLaunch = false
	@ObservationIgnored var storageMigrationFailureID: UUID?

	@ObservationIgnored let runtimeInstallSlot = TaskSlot()

	/// True when no activity and no refresh is in flight. Shared by the real and simulated actions.
	package var canRequestDockLaunch: Bool {
		lifecycle.activity == .idle && !lifecycle.state.refresh.isChecking
	}

	/// True when menus can start the game.
	package var canLaunchGame: Bool {
		arknights.gameSession.canLaunch
	}

	/// True while the Anti-Cheat notice waits in the launcher window for a launch to continue.
	package var isACEWarningPending: Bool {
		arknights.pendingACEWarningRegion != nil
	}

	/// Whole-percent progress of a running game download, or nil when none is measurable.
	package var downloadPercent: Int? {
		guard arknights.installation.isDownloading,
			let progress = arknights.installation.progress, !progress.isVerifying
		else { return nil }
		return Int(progress.fraction * 100)
	}

	/// True while the running or starting game can be stopped from menus.
	package var canStopGame: Bool {
		arknights.gameSession.canStopGame
	}

	/// Short status line shown at the top of the menu bar menu while headless.
	package var menuBarStatusText: String {
		if let downloadPercent { return "Downloading \(downloadPercent)%" }
		let region = arknights.gameSession.activeGameRegion ?? arknights.installation.region
		return windowController.menuBarStatusText(region: region)
	}

	/// True while a storage migration owns the launcher; checks and downloads wait.
	var isMigratingStorage: Bool {
		lifecycle.activity == .maintaining(.migratingStorage)
	}
	init(
		api: any LauncherAPIProviding = LauncherAPI(),
		installer: (any GameInstalling)? = nil,
		paths: AppPaths = .load(),
		artworkCache: ArtworkCache? = nil,
		preferences: LauncherPreferencesStore,
		announcementService: LauncherAnnouncementService = LauncherAnnouncementService(),
		launcherIconManager: LauncherIconManager? = nil,
		presetCatalog: PresetCatalogService? = nil,
		gameCompatibilityManager: GameCompatibilityManager? = nil,
		checkIntelTranslation: @escaping @Sendable () async -> IntelTranslationCheck = {
			await RosettaAvailability.check()
		},
		installRosettaSystemSoftware:
			@escaping @Sendable () async throws
			-> IntelTranslationProcessResult = {
				try await RosettaInstaller.install()
			},
		arguments: [String] = ProcessInfo.processInfo.arguments,
		isOptionKeyPressed: Bool = false
	) {
		self.preferences = preferences
		self.paths = paths
		#if DEBUG
			self.api = api
		#endif

		let launcherLog = LauncherLog(fileURL: paths.launcherLogFile)
		let debugLoggingEnabled = preferences.value(
			LauncherPreferencesStore.Key.debugLoggingEnabled)
		launcherLog.setDebugEnabled(debugLoggingEnabled)
		log = launcherLog
		StartupTimeline.shared.attach(launcherLog)
		let playtimeStatistics = PlaytimeStatisticsController(
			fileURL: paths.playtimeStatistics,
			log: launcherLog
		)
		let lifecycle = LauncherLifecycleStore(log: launcherLog)
		self.lifecycle = lifecycle
		let selectionStore = RuntimeSelectionStore(
			fileURL: paths.runtimeSelectionFile, log: launcherLog)
		self.selectionStore = selectionStore
		let runtimeSelection = RuntimeSelectionController(
			paths: paths,
			selectionStore: selectionStore,
			lifecycle: lifecycle,
			log: launcherLog
		)
		self.runtimeSelection = runtimeSelection
		let settings = LauncherPreferencesController(store: preferences, log: launcherLog)
		self.settings = settings
		let iconManager = launcherIconManager ?? LauncherIconManager()
		self.launcherIconManager = iconManager
		let catalog =
			presetCatalog
			?? PresetCatalogService(cacheDirectory: paths.presetGalleryCache, log: launcherLog)
		self.presetCatalog = catalog
		let resolvedCompatibilityManager =
			gameCompatibilityManager ?? GameCompatibilityManager(log: launcherLog)
		let resolvedArtworkCache = artworkCache ?? ArtworkCache(directory: paths.artworkCache)
		let gameInstaller =
			installer
			?? GameInstaller(
				api: api,
				compatibilityManager: resolvedCompatibilityManager,
				log: launcherLog,
				reuseSourceDirectories: { [preferences] region in
					await MainActor.run {
						GameRegion.allCases
							.filter { $0 != region }
							.map {
								preferences.installDirectory(
									for: $0, default: paths.gameInstall(for: $0))
							}
					}
				}
			)
		let installation = InstallationController(
			lifecycle: lifecycle,
			installer: gameInstaller,
			paths: paths,
			preferences: preferences,
			log: launcherLog
		)
		let intelTranslation = IntelTranslationController(
			lifecycle: lifecycle,
			runtimeLane: { [weak runtimeSelection] in
				runtimeSelection?.selectedLane ?? paths.runtimeLane
			},
			checkIntelTranslation: checkIntelTranslation,
			installRosettaSystemSoftware: installRosettaSystemSoftware,
			log: launcherLog
		)
		self.intelTranslation = intelTranslation
		let customization = CustomizationController(
			lifecycle: lifecycle,
			paths: paths,
			preferences: preferences,
			log: launcherLog,
			artworkCache: resolvedArtworkCache,
			launcherIconManager: iconManager,
			region: { [weak installation] in installation?.region ?? .global },
			usesDynamicTheme: { [weak settings] in settings?.usesDynamicTheme ?? true }
		)
		self.customization = customization
		let communication = LauncherCommunicationController(
			lifecycle: lifecycle,
			announcementService: announcementService,
			preferences: preferences,
			log: launcherLog
		)
		self.communication = communication
		let refreshController = LauncherRefreshController(
			lifecycle: lifecycle,
			installation: installation,
			customization: customization,
			communication: communication,
			settings: settings,
			api: api,
			log: launcherLog
		)
		self.refreshController = refreshController
		let storage = StorageMaintenanceController(
			lifecycle: lifecycle,
			paths: paths,
			clearGalleryCache: { try await catalog.clearCaches() },
			log: launcherLog,
			regionProvider: { [weak installation] in installation?.region ?? .global },
			laneProvider: { [weak runtimeSelection] in
				runtimeSelection?.selectedLane ?? paths.runtimeLane
			}
		)
		let storageOverview = StorageOverviewController(
			lifecycle: lifecycle,
			paths: paths,
			preferences: preferences,
			log: launcherLog,
			regionProvider: { [weak installation] in installation?.region ?? .global }
		)
		self.storageOverview = storageOverview
		let gameSession = GameSessionController(
			lifecycle: lifecycle,
			installation: installation,
			settings: settings,
			intelTranslation: intelTranslation,
			paths: paths,
			log: launcherLog,
			gameCompatibilityManager: resolvedCompatibilityManager,
			playtimeStatistics: playtimeStatistics,
			graphicsDiagnosticsEnabled: arguments.contains("--graphics-diagnostics"),
			runtimeLane: { [weak runtimeSelection] in
				runtimeSelection?.selectedLane ?? paths.runtimeLane
			}
		)
		environmentRefresh = GameEnvironmentRefreshController(
			lifecycle: lifecycle,
			paths: paths,
			compatibilityManager: resolvedCompatibilityManager,
			lane: { [weak runtimeSelection] in
				runtimeSelection?.selectedLane ?? paths.runtimeLane
			},
			installedRegions: { [weak installation] in installation?.installedRegions ?? [] },
			gameDirectory: { [preferences] region in
				preferences.installDirectory(for: region, default: paths.gameInstall(for: region))
			},
			isLaunchPendingOrActive: { [weak gameSession] in
				gameSession?.isLaunchPendingOrActive ?? false
			},
			unstoppedPrefixes: gameSession.unstoppedPrefixes,
			log: launcherLog
		)
		runtimeSelection.isLaunchInProgress = { [weak gameSession] in
			gameSession?.isLaunchPendingOrActive ?? false
		}
		discordPresence = DiscordPresenceController(
			lifecycle: lifecycle,
			preferences: settings,
			log: launcherLog,
			region: { [weak installation] in installation?.region ?? .global }
		)

		let notificationScheduler = makeNotificationScheduler()
		let reminders = ResetReminderController(
			scheduler: notificationScheduler,
			settings: settings,
			installedRegions: { [weak installation] in
				installation?.hasLoadedInstalledRegions == true
					? installation?.installedRegions : nil
			},
			selectedRegion: { [weak installation] in installation?.region ?? .global },
			log: launcherLog
		)
		self.reminders = reminders
		downloadNotifier = DownloadFinishedNotifier(
			scheduler: notificationScheduler,
			settings: settings,
			isLauncherFrontmost: { NSApp.isActive && NSApp.keyWindow != nil },
			log: launcherLog
		)
		screenshots = GameScreenshotController(
			lifecycle: lifecycle,
			settings: settings,
			paths: paths,
			scheduler: notificationScheduler,
			region: { [weak gameSession, weak installation] in
				gameSession?.activeGameRegion ?? installation?.region ?? .global
			},
			log: launcherLog
		)

		arknights = ArknightsGame(
			installation: installation,
			gameSession: gameSession,
			storage: storage,
			playtimeStatistics: playtimeStatistics,
			preferences: settings.arknights
		)

		let parsedStartupOptions = StartupOptions(arguments: arguments)
		startupOptions = parsedStartupOptions
		#if DEBUG
			let isDeveloperPreview = DeveloperSimulationState.isPreviewArgument(arguments)
		#else
			let isDeveloperPreview = false
		#endif
		let startsHeadless =
			!isDeveloperPreview
			&& settings.skipsLauncherOnStartup
			&& !isOptionKeyPressed
			&& !parsedStartupOptions.installOnLaunch
			&& !OnboardingProgressStore(defaults: preferences.defaults).needsOnboarding
		windowController = LauncherWindowController(
			lifecycle: lifecycle,
			settings: settings,
			startsHeadless: startsHeadless
		)

		wireCallbacks()

		#if DEBUG
			developerSimulation = isDeveloperPreview ? DeveloperSimulationState() : nil
			if let developerSimulation {
				applyDeveloperSimulation(developerSimulation)
				Task { [weak self] in
					guard let self else { return }
					_ = await customization.loadCustomAppIcon()
					await loadDeveloperArtwork()
					customization.markInitialArtworkLoadComplete()
				}
				log.info(.app, "developer-simulation-started")
				return
			}
		#endif

		beginStartup()
		reminders.start()
		screenshots.start()

		let system = DiagnosticsEnvironment.System.current(
			rosetta: lifecycle.state.readiness.intelTranslation.diagnosticName,
			displays: [])
		let os = ProcessInfo.processInfo.operatingSystemVersion
		log.info(
			.app, "started",
			[
				"version": IssueReportURL.appVersion,
				"build": DiagnosticsEnvironment.App.current().build,
				"macos": "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)",
				"chip": system.chip,
				"memoryGB": system.memoryGB,
				"rosetta": system.rosetta,
				"lane": runtimeSelection.selectedLane.rawValue,
				"server": installation.region.rawValue,
				"installLocation": installation.installDirectory,
				"timeZone": TimeZone.current.identifier,
				"debugLogging": debugLoggingEnabled,
			])
	}

	deinit {
		startupTask?.cancel()
	}

	func waitForStartup() async -> Bool {
		await startupTask?.value ?? true
	}
}
