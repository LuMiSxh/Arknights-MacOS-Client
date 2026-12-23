// SPDX-License-Identifier: MPL-2.0

import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsCore
@testable import ArknightsLauncherServices

private func makeIsolatedDefaults() -> (suiteName: String, defaults: UserDefaults) {
	let suiteName = "com.lumisxh.arknights-client.test.\(UUID().uuidString)"
	guard let defaults = UserDefaults(suiteName: suiteName) else {
		fatalError("Failed to create UserDefaults suite \(suiteName)")
	}
	defaults.removePersistentDomain(forName: suiteName)
	return (suiteName, defaults)
}

@Test
func devPromptTriggersOnFirstLaunchAndBuildUpgradeOnly() {
	let (suiteName, devDefaults) = makeIsolatedDefaults()
	defer { devDefaults.removePersistentDomain(forName: suiteName) }

	let summary = DevDataImportSummary(
		hasStablePreferences: true,
		linkedGameRegions: [.global],
		hasStableRuntimesOrEnvironments: false,
		hasStableArtworkOrPlaytime: false
	)
	let emptySummary = DevDataImportSummary(
		hasStablePreferences: false,
		linkedGameRegions: [],
		hasStableRuntimesOrEnvironments: false,
		hasStableArtworkOrPlaytime: false
	)

	let buildOne = AppBuildProfile.resolve(
		infoDictionary: [
			AppBuildProfile.infoPlistProfileKey: "dev",
			AppBuildProfile.infoPlistCommitKey: "aaaa1111",
			"CFBundleVersion": "202612231200",
		]
	)
	let buildOneRebuilt = AppBuildProfile.resolve(
		infoDictionary: [
			AppBuildProfile.infoPlistProfileKey: "dev",
			AppBuildProfile.infoPlistCommitKey: "aaaa1111",
			"CFBundleVersion": "202612231430",
		]
	)
	let buildTwo = AppBuildProfile.resolve(
		infoDictionary: [
			AppBuildProfile.infoPlistProfileKey: "dev",
			AppBuildProfile.infoPlistCommitKey: "bbbb2222",
			"CFBundleVersion": "202612241200",
		]
	)

	#expect(
		!DevDataImportService.shouldPromptOnLaunch(
			buildProfile: .release, devDefaults: devDefaults, summary: summary
		))
	#expect(
		!DevDataImportService.shouldPromptOnLaunch(
			buildProfile: .preview, devDefaults: devDefaults, summary: summary
		))
	#expect(
		!DevDataImportService.shouldPromptOnLaunch(
			buildProfile: buildOne, devDefaults: devDefaults, summary: emptySummary
		))
	#expect(
		DevDataImportService.shouldPromptOnLaunch(
			buildProfile: buildOne, devDefaults: devDefaults, summary: summary
		))
	#expect(!DevDataImportService.hasExistingDevState(devDefaults: devDefaults))

	DevDataImportService.recordPromptHandled(buildProfile: buildOne, devDefaults: devDefaults)
	#expect(DevDataImportService.hasExistingDevState(devDefaults: devDefaults))
	#expect(
		!DevDataImportService.shouldPromptOnLaunch(
			buildProfile: buildOne, devDefaults: devDefaults, summary: summary
		))
	#expect(
		!DevDataImportService.shouldPromptOnLaunch(
			buildProfile: buildOneRebuilt, devDefaults: devDefaults, summary: summary
		))
	#expect(
		DevDataImportService.shouldPromptOnLaunch(
			buildProfile: buildTwo, devDefaults: devDefaults, summary: summary
		))
}

@Test
func importCopiesPreferencesLinksGamesAndClonesRuntimesWithoutMutatingStable() throws {
	let temporary = try TemporaryDirectory("DevDataImport")
	defer { temporary.remove() }
	let root = temporary.url
	let fileManager = FileManager.default

	let stablePaths = AppPaths(
		bundleIdentifier: AppPaths.stableBundleIdentifier,
		applicationSupportDirectory: root.appending(path: "Support"),
		cachesDirectory: root.appending(path: "Caches"),
		libraryDirectory: root.appending(path: "Library")
	)
	let devPaths = AppPaths(
		bundleIdentifier: AppPaths.developmentBundleIdentifier,
		applicationSupportDirectory: root.appending(path: "Support"),
		cachesDirectory: root.appending(path: "Caches"),
		libraryDirectory: root.appending(path: "Library")
	)

	let (stableSuite, stableDefaults) = makeIsolatedDefaults()
	let (devSuite, devDefaults) = makeIsolatedDefaults()
	defer {
		stableDefaults.removePersistentDomain(forName: stableSuite)
		devDefaults.removePersistentDomain(forName: devSuite)
	}

	// Stable preferences, including a default-location Global install and custom-location CN install.
	stableDefaults.set(
		GameRegion.china.rawValue, forKey: LauncherPreferencesStore.Key.selectedRegion)
	stableDefaults.set(true, forKey: LauncherPreferencesStore.Key.showsServerResetCountdown.name)
	stableDefaults.set(
		"ignored-icon-build", forKey: LauncherPreferencesStore.Key.lastAppliedDynamicIconBuild)

	let stableDefaultGlobal = stablePaths.gameInstall(for: .global)
	try fileManager.createDirectory(at: stableDefaultGlobal, withIntermediateDirectories: true)
	try Data("game-data".utf8).write(to: stableDefaultGlobal.appending(path: "Arknights.exe"))

	let customCN = root.appending(path: "CustomGames/CN", directoryHint: .isDirectory)
	try fileManager.createDirectory(at: customCN, withIntermediateDirectories: true)
	try Data("cn-data".utf8).write(to: customCN.appending(path: "Arknights.exe"))
	stableDefaults.set(customCN.path, forKey: LauncherPreferencesStore.Key.installPath(for: .china))

	// Lightweight state + runtimes/environments in stable.
	try fileManager.createDirectory(
		at: stablePaths.artworkDirectory, withIntermediateDirectories: true)
	try Data("img".utf8).write(to: stablePaths.artworkDirectory.appending(path: "hero.png"))
	try Data("{\"total\":42}".utf8).write(to: stablePaths.playtimeStatistics)

	let stableRuntimeFile = stablePaths.runtimeRoot.appending(path: "arm-1.1.0/RUNTIME.json")
	try fileManager.createDirectory(
		at: stableRuntimeFile.deletingLastPathComponent(), withIntermediateDirectories: true
	)
	try Data("{\"version\":\"1.1.0\"}".utf8).write(to: stableRuntimeFile)
	try Data("{\"lane\":\"arm\"}".utf8).write(to: stablePaths.runtimeSelectionFile)

	let stablePrefixFile = stablePaths.winePrefix(for: .yostar, lane: .arm).appending(
		path: "user.reg")
	try fileManager.createDirectory(
		at: stablePrefixFile.deletingLastPathComponent(), withIntermediateDirectories: true
	)
	try Data("REG".utf8).write(to: stablePrefixFile)

	let summary = DevDataImportService.inspect(
		stablePaths: stablePaths,
		stableDefaults: stableDefaults,
		fileManager: fileManager
	)
	#expect(summary.hasStablePreferences)
	#expect(Set(summary.linkedGameRegions) == Set([.global, .china]))
	#expect(summary.hasStableArtworkOrPlaytime)
	#expect(summary.hasStableRuntimesOrEnvironments)

	let result = try DevDataImportService.importFromStableSync(
		stablePaths: stablePaths,
		devPaths: devPaths,
		stableDefaults: stableDefaults,
		devDefaults: devDefaults,
		options: DevDataImportOptions(),
		fileManager: fileManager
	)

	#expect(result.copiedPreferenceCount >= 2)
	#expect(Set(result.linkedGameRegions) == Set([.global, .china]))
	#expect(result.clonedRuntimes)
	#expect(result.clonedEnvironments)

	// Preferences copied, excluded keys skipped.
	#expect(
		devDefaults.string(forKey: LauncherPreferencesStore.Key.selectedRegion)
			== GameRegion.china.rawValue)
	#expect(devDefaults.bool(forKey: LauncherPreferencesStore.Key.showsServerResetCountdown.name))
	#expect(
		devDefaults.object(forKey: LauncherPreferencesStore.Key.lastAppliedDynamicIconBuild) == nil)

	// Game folders linked (not copied into dev's Games directory).
	#expect(
		devDefaults.string(forKey: LauncherPreferencesStore.Key.installPath(for: .global))
			== stableDefaultGlobal.path
	)
	#expect(
		devDefaults.string(forKey: LauncherPreferencesStore.Key.installPath(for: .china))
			== customCN.path
	)
	#expect(!fileManager.fileExists(atPath: devPaths.gameInstall(for: .global).path))

	// Artwork, playtime, runtimes, and Wine environments exist in dev and stay isolated from stable.
	#expect(
		fileManager.fileExists(atPath: devPaths.artworkDirectory.appending(path: "hero.png").path))
	#expect(fileManager.fileExists(atPath: devPaths.playtimeStatistics.path))
	#expect(
		fileManager.fileExists(
			atPath: devPaths.runtimeRoot.appending(path: "arm-1.1.0/RUNTIME.json").path
		))
	let devPrefixFile = devPaths.winePrefix(for: .yostar, lane: .arm).appending(path: "user.reg")
	#expect(fileManager.fileExists(atPath: devPrefixFile.path))

	// Modifying dev's cloned prefix leaves stable untouched.
	try Data("DEV-MODIFIED".utf8).write(to: devPrefixFile)
	#expect(try Data(contentsOf: stablePrefixFile) == Data("REG".utf8))
}
