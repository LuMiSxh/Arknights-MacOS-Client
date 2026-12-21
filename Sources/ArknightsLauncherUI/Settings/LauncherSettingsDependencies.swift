// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsCustomization
import ArknightsGameRuntime
import ArknightsLauncherServices

/// Every controller and action the settings sheet reads. The composition root builds it once.
/// Shell pages read the shell members; the game's own pages and slots read `arknights`.
struct LauncherSettingsDependencies {
	let arknights: ArknightsGame
	/// The active game's shell interface. `nil` while the active game has no module yet.
	let game: (any ActiveGameContext)?
	let revealApplication: () -> Void
	let settings: LauncherPreferencesController
	let customization: CustomizationController
	let communication: LauncherCommunicationController
	let runtimeSelection: RuntimeSelectionController
	let intelTranslation: IntelTranslationController
	let lifecycle: LauncherLifecycleStore
	let reminders: ResetReminderController
	let downloadNotifier: DownloadFinishedNotifier
	let screenshots: GameScreenshotController
	let storageOverview: StorageOverviewController
	let presetCatalog: PresetCatalogService
	let launcherIconManager: LauncherIconManager
	let branding: LauncherBranding?
	let actions: any LauncherActions
}

extension LauncherViewModel {
	var settingsDependencies: LauncherSettingsDependencies {
		LauncherSettingsDependencies(
			arknights: arknights,
			game: arknights,
			revealApplication: arknights.storage.revealApplication,
			settings: settings,
			customization: customization,
			communication: communication,
			runtimeSelection: runtimeSelection,
			intelTranslation: intelTranslation,
			lifecycle: lifecycle,
			reminders: reminders,
			downloadNotifier: downloadNotifier,
			screenshots: screenshots,
			storageOverview: storageOverview,
			presetCatalog: presetCatalog,
			launcherIconManager: launcherIconManager,
			branding: refreshController.branding,
			actions: actions
		)
	}
}
