// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsGameRuntime
import Foundation

/// Snapshot of data present in the stable `Arknights Client` installation that a development build
/// can copy or link without modifying the stable install.
package struct DevDataImportSummary: Equatable, Sendable {
	package let hasStablePreferences: Bool
	package let linkedGameRegions: [GameRegion]
	package let hasStableRuntimesOrEnvironments: Bool
	package let hasStableArtworkOrPlaytime: Bool
	package let replacesSettings: Bool
	package let replacesInstalledGames: Bool
	package let replacesArtworkOrPlaytime: Bool
	package let replacesRuntimesOrEnvironments: Bool
	/// The development build has game environments of its own, with their sign-ins.
	package let hasDevelopmentEnvironments: Bool

	package init(
		hasStablePreferences: Bool,
		linkedGameRegions: [GameRegion],
		hasStableRuntimesOrEnvironments: Bool,
		hasStableArtworkOrPlaytime: Bool,
		replacesSettings: Bool = false,
		replacesInstalledGames: Bool = false,
		replacesArtworkOrPlaytime: Bool = false,
		replacesRuntimesOrEnvironments: Bool = false,
		hasDevelopmentEnvironments: Bool = false
	) {
		self.replacesSettings = replacesSettings
		self.replacesInstalledGames = replacesInstalledGames
		self.replacesArtworkOrPlaytime = replacesArtworkOrPlaytime
		self.replacesRuntimesOrEnvironments = replacesRuntimesOrEnvironments
		self.hasDevelopmentEnvironments = hasDevelopmentEnvironments
		self.hasStablePreferences = hasStablePreferences
		self.linkedGameRegions = linkedGameRegions
		self.hasStableRuntimesOrEnvironments = hasStableRuntimesOrEnvironments
		self.hasStableArtworkOrPlaytime = hasStableArtworkOrPlaytime
	}

	package var hasImportableData: Bool {
		hasStablePreferences
			|| !linkedGameRegions.isEmpty
			|| hasStableRuntimesOrEnvironments
			|| hasStableArtworkOrPlaytime
	}
}

/// User-selected categories to import from the stable installation into a development build.
package struct DevDataImportOptions: Equatable, Sendable {
	package var copyPreferences: Bool
	package var linkInstalledGames: Bool
	package var copyArtworkAndPlaytime: Bool
	package var cloneRuntimesAndEnvironments: Bool

	package init(
		copyPreferences: Bool = true,
		linkInstalledGames: Bool = true,
		copyArtworkAndPlaytime: Bool = true,
		cloneRuntimesAndEnvironments: Bool = true
	) {
		self.copyPreferences = copyPreferences
		self.linkInstalledGames = linkInstalledGames
		self.copyArtworkAndPlaytime = copyArtworkAndPlaytime
		self.cloneRuntimesAndEnvironments = cloneRuntimesAndEnvironments
	}

	/// The preselection of the sheet. Own environments hold sign-ins, so they stay unless asked.
	package init(recommendedFor summary: DevDataImportSummary) {
		self.init(
			copyPreferences: summary.hasStablePreferences,
			linkInstalledGames: !summary.linkedGameRegions.isEmpty,
			copyArtworkAndPlaytime: summary.hasStableArtworkOrPlaytime,
			cloneRuntimesAndEnvironments: summary.hasStableRuntimesOrEnvironments
				&& !summary.hasDevelopmentEnvironments
		)
	}

	package var hasAnySelection: Bool {
		copyPreferences
			|| linkInstalledGames
			|| copyArtworkAndPlaytime
			|| cloneRuntimesAndEnvironments
	}
}

/// Summary of what an import copied or linked into the development build's isolated data folder.
package struct DevDataImportResult: Equatable, Sendable {
	package let copiedPreferenceCount: Int
	package let linkedGameRegions: [GameRegion]
	package let clonedRuntimes: Bool
	package let clonedEnvironments: Bool
}

package enum DevDataImportError: Error, LocalizedError, Sendable {
	case copyFailed(item: String, reason: String)
	case symbolicLink(item: String)
	case restoreFailed(item: String, backupPath: String)
	case launcherBusy
	case releaseAppRunning
	case wineServerRunning

	package var errorDescription: String? {
		switch self {
		case .copyFailed(let item, let reason):
			"Could not copy \(item) from Arknights Client: \(reason)"
		case .symbolicLink(let item):
			"Could not import \(item): it is a symbolic link."
		case .restoreFailed(let item, let backupPath):
			"Could not restore \(item). The previous copy is at \(backupPath)."
		case .launcherBusy:
			"Wait for the current operation to finish, then import again."
		case .releaseAppRunning:
			"Quit Arknights Client, then import again."
		case .wineServerRunning:
			"Wine is still running for a game environment. Quit the game, then import again."
		}
	}
}

/// The checks that refuse an import while another process can change the data.
package struct DevDataImportBlockers: Sendable {
	let isReleaseAppRunning: @Sendable () -> Bool
	let isWineServerRunning: @Sendable (_ prefix: URL) throws -> Bool

	package init(
		isReleaseAppRunning: @escaping @Sendable () -> Bool,
		isWineServerRunning: @escaping @Sendable (_ prefix: URL) throws -> Bool
	) {
		self.isReleaseAppRunning = isReleaseAppRunning
		self.isWineServerRunning = isWineServerRunning
	}

	package static let live = DevDataImportBlockers(
		isReleaseAppRunning: {
			!NSRunningApplication.runningApplications(
				withBundleIdentifier: AppPaths.stableBundleIdentifier
			).isEmpty
		},
		isWineServerRunning: { try WineServerLock.isHeld(forPrefix: $0) }
	)
}

/// Copies preferences and lightweight state, links existing game folders, and optionally clones
/// runtimes/Wine environments from the stable `Arknights Client` into an isolated dev build.
///
/// The stable installation's preferences and files are read-only inputs and are never mutated.
package enum DevDataImportService {
	private static let excludedPreferenceKeys: Set<String> = [
		LauncherPreferencesStore.Key.devLastPromptedBuildStamp,
		LauncherPreferencesStore.Key.lastAppliedDynamicIconHue,
		LauncherPreferencesStore.Key.lastAppliedDynamicIconBuild,
	]

	private static let installPathKeys: Set<String> = Set(
		GameRegion.allCases.map { LauncherPreferencesStore.Key.installPath(for: $0) }
	)

	/// Resolves the canonical stable `AppPaths` for reading stable state.
	package static func stablePaths(fileManager: FileManager = .default) -> AppPaths {
		AppPaths(
			fileManager: fileManager,
			bundleIdentifier: AppPaths.stableBundleIdentifier
		)
	}

	/// Inspects the stable installation and reports what can be imported or linked.
	package static func inspect(
		stablePaths: AppPaths,
		stableDefaults: UserDefaults?,
		devPaths: AppPaths,
		devDefaults: UserDefaults,
		fileManager: FileManager = .default
	) -> DevDataImportSummary {
		let hasPreferences = hasPersistedPreferences(in: stableDefaults)
		let linkedRegions = existingGameDirectories(
			stablePaths: stablePaths,
			stableDefaults: stableDefaults,
			fileManager: fileManager
		).map(\.region)

		let environmentsDirectory = environmentsDirectory(of: stablePaths)
		let hasRuntimesOrEnvironments =
			directoryHasEntries(stablePaths.runtimeRoot, fileManager: fileManager)
			|| directoryHasEntries(environmentsDirectory, fileManager: fileManager)
			|| fileManager.fileExists(atPath: stablePaths.runtimeSelectionFile.path)

		let hasArtworkOrPlaytime =
			directoryHasEntries(stablePaths.artworkDirectory, fileManager: fileManager)
			|| fileManager.fileExists(atPath: stablePaths.playtimeStatistics.path)

		let hasDevelopmentEnvironments = directoryHasEntries(
			Self.environmentsDirectory(of: devPaths), fileManager: fileManager)
		let linksOverOwnGame = existingGameDirectories(
			stablePaths: devPaths,
			stableDefaults: devDefaults,
			fileManager: fileManager
		).contains { linkedRegions.contains($0.region) }

		return DevDataImportSummary(
			hasStablePreferences: hasPreferences,
			linkedGameRegions: linkedRegions,
			hasStableRuntimesOrEnvironments: hasRuntimesOrEnvironments,
			hasStableArtworkOrPlaytime: hasArtworkOrPlaytime,
			replacesSettings: hasPreferences && hasPersistedPreferences(in: devDefaults),
			replacesInstalledGames: linksOverOwnGame,
			replacesArtworkOrPlaytime: hasArtworkOrPlaytime
				&& (directoryHasEntries(devPaths.artworkDirectory, fileManager: fileManager)
					|| fileManager.fileExists(atPath: devPaths.playtimeStatistics.path)),
			replacesRuntimesOrEnvironments: hasRuntimesOrEnvironments
				&& (hasDevelopmentEnvironments
					|| directoryHasEntries(devPaths.runtimeRoot, fileManager: fileManager)),
			hasDevelopmentEnvironments: hasDevelopmentEnvironments
		)
	}

	/// Returns true when a packaged dev build should offer to import from the stable install:
	/// only until one build has handled the offer. Later builds never ask again.
	package static func shouldPromptOnLaunch(
		buildProfile: AppBuildProfile,
		devDefaults: UserDefaults,
		summary: DevDataImportSummary
	) -> Bool {
		guard buildProfile.isPackagedDevelopment,
			summary.hasImportableData
		else {
			return false
		}
		return devDefaults.string(forKey: LauncherPreferencesStore.Key.devLastPromptedBuildStamp)
			== nil
	}

	/// Marks the offer as handled so it never appears again.
	package static func recordPromptHandled(
		buildProfile: AppBuildProfile,
		devDefaults: UserDefaults
	) {
		guard let buildStamp = buildProfile.developmentInfo?.buildStamp else { return }
		devDefaults.set(buildStamp, forKey: LauncherPreferencesStore.Key.devLastPromptedBuildStamp)
	}

	/// Copies selected settings and files from stable into dev. Holds the launcher's exclusive
	/// activity, so no game launch, installation, or maintenance overlaps the copy.
	@MainActor
	package static func importFromStable(
		lifecycle: LauncherLifecycleStore,
		stablePaths: AppPaths,
		devPaths: AppPaths,
		stableSuiteName: String = AppPaths.stableBundleIdentifier,
		devSuiteName: String?,
		options: DevDataImportOptions,
		blockers: DevDataImportBlockers = .live
	) async throws -> DevDataImportResult {
		guard let lease = lifecycle.begin(.maintaining(.importingData)) else {
			throw DevDataImportError.launcherBusy
		}
		defer { lifecycle.end(lease) }
		return try await copyFromStable(
			stablePaths: stablePaths,
			devPaths: devPaths,
			stableSuiteName: stableSuiteName,
			devSuiteName: devSuiteName,
			options: options,
			blockers: blockers
		)
	}

	@concurrent
	private static func copyFromStable(
		stablePaths: AppPaths,
		devPaths: AppPaths,
		stableSuiteName: String,
		devSuiteName: String?,
		options: DevDataImportOptions,
		blockers: DevDataImportBlockers
	) async throws -> DevDataImportResult {
		let stableDefaults = UserDefaults(suiteName: stableSuiteName)
		let devDefaults = devSuiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
		return try importFromStableSync(
			stablePaths: stablePaths,
			devPaths: devPaths,
			stableDefaults: stableDefaults,
			devDefaults: devDefaults,
			options: options,
			blockers: blockers
		)
	}

	/// Synchronous implementation used directly by unit tests and `importFromStable(...)`.
	/// Files are replaced all together or not at all; preferences change only after that.
	package static func importFromStableSync(
		stablePaths: AppPaths,
		devPaths: AppPaths,
		stableDefaults: UserDefaults?,
		devDefaults: UserDefaults,
		options: DevDataImportOptions,
		blockers: DevDataImportBlockers,
		fileManager: FileManager = .default
	) throws -> DevDataImportResult {
		let refuseIfBlocked = {
			try refuseIfRunning(
				blockers, stablePaths: stablePaths, devPaths: devPaths, fileManager: fileManager)
		}
		try refuseIfBlocked()
		if options.cloneRuntimesAndEnvironments {
			// A linked environment would stay shared with the release app after the copy.
			for environment in try environmentFolders(of: stablePaths, fileManager: fileManager)
			where try DevDataReplacement.itemType(at: environment, fileManager: fileManager)
				== .typeSymbolicLink
			{
				throw DevDataImportError.symbolicLink(item: "game environments")
			}
		}

		// The app can be opened during a long copy, so the checks run again before the swap.
		let replaced = try DevDataReplacement.perform(
			replacementItems(stablePaths: stablePaths, devPaths: devPaths, options: options),
			fileManager: fileManager,
			beforeSwap: refuseIfBlocked
		)

		var copiedPreferenceCount = 0
		if options.copyPreferences, let stableDefaults {
			for preference in copyablePreferenceNames() {
				if let value = stableDefaults.object(forKey: preference) {
					devDefaults.set(value, forKey: preference)
					copiedPreferenceCount += 1
				}
			}
		}

		var linkedRegions: [GameRegion] = []
		if options.linkInstalledGames {
			for entry in existingGameDirectories(
				stablePaths: stablePaths,
				stableDefaults: stableDefaults,
				fileManager: fileManager
			) {
				devDefaults.set(
					entry.url.path,
					forKey: LauncherPreferencesStore.Key.installPath(for: entry.region)
				)
				linkedRegions.append(entry.region)
			}
		}

		return DevDataImportResult(
			copiedPreferenceCount: copiedPreferenceCount,
			linkedGameRegions: linkedRegions,
			clonedRuntimes: replaced.contains(devPaths.runtimeRoot)
				|| replaced.contains(devPaths.runtimeSelectionFile),
			clonedEnvironments: replaced.contains(environmentsDirectory(of: devPaths))
		)
	}

	private static func replacementItems(
		stablePaths: AppPaths,
		devPaths: AppPaths,
		options: DevDataImportOptions
	) -> [DevDataReplacement.Item] {
		var items: [DevDataReplacement.Item] = []
		func add(_ source: URL, _ destination: URL, _ label: String) {
			items.append(.init(source: source, destination: destination, label: label))
		}
		if options.copyArtworkAndPlaytime {
			add(stablePaths.artworkDirectory, devPaths.artworkDirectory, "custom artwork")
			add(stablePaths.themeCache, devPaths.themeCache, "theme cache")
			add(stablePaths.playtimeStatistics, devPaths.playtimeStatistics, "playtime statistics")
		}
		if options.cloneRuntimesAndEnvironments {
			// On APFS volumes, `FileManager.copyItem` uses instant Copy-on-Write cloning, so
			// runtimes and Wine prefixes take negligible extra space while staying isolated.
			add(stablePaths.runtimeRoot, devPaths.runtimeRoot, "runtimes")
			add(
				stablePaths.runtimeSelectionFile, devPaths.runtimeSelectionFile, "runtime selection"
			)
			add(
				environmentsDirectory(of: stablePaths), environmentsDirectory(of: devPaths),
				"game environments")
		}
		return items
	}

	private static func refuseIfRunning(
		_ blockers: DevDataImportBlockers,
		stablePaths: AppPaths,
		devPaths: AppPaths,
		fileManager: FileManager
	) throws {
		guard !blockers.isReleaseAppRunning() else { throw DevDataImportError.releaseAppRunning }
		for paths in [stablePaths, devPaths] {
			for prefix in try environmentFolders(of: paths, fileManager: fileManager)
			where try blockers.isWineServerRunning(prefix) {
				throw DevDataImportError.wineServerRunning
			}
		}
	}

	private static func environmentsDirectory(of paths: AppPaths) -> URL {
		paths.applicationSupportRoot.appending(path: "Environments", directoryHint: .isDirectory)
	}

	private static func environmentFolders(
		of paths: AppPaths, fileManager: FileManager
	) throws -> [URL] {
		let directory = environmentsDirectory(of: paths)
		do {
			return try fileManager.contentsOfDirectory(atPath: directory.path)
				.map { directory.appending(path: $0, directoryHint: .isDirectory) }
		} catch  where AppPaths.isMissingPathError(error) {
			return []
		}
	}

	private static func copyablePreferenceNames() -> [String] {
		LauncherPreferencesStore.Key.all
			.map(\.name)
			.filter { !excludedPreferenceKeys.contains($0) && !installPathKeys.contains($0) }
	}

	private static func hasPersistedPreferences(in defaults: UserDefaults?) -> Bool {
		guard let defaults else { return false }
		return LauncherPreferencesStore.Key.all.contains { preference in
			!excludedPreferenceKeys.contains(preference.name)
				&& defaults.object(forKey: preference.name) != nil
		}
	}

	private static func existingGameDirectories(
		stablePaths: AppPaths,
		stableDefaults: UserDefaults?,
		fileManager: FileManager
	) -> [(region: GameRegion, url: URL)] {
		GameRegion.allCases.compactMap { region in
			let customPath = stableDefaults?.string(
				forKey: LauncherPreferencesStore.Key.installPath(for: region)
			)
			let candidate =
				customPath.map { URL(filePath: $0, directoryHint: .isDirectory) }
				?? stablePaths.gameInstall(for: region)
			guard directoryHasEntries(candidate, fileManager: fileManager) else { return nil }
			return (region, candidate)
		}
	}

	private static func directoryHasEntries(
		_ url: URL,
		fileManager: FileManager
	) -> Bool {
		var isDirectory: ObjCBool = false
		guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory),
			isDirectory.boolValue
		else {
			return false
		}
		do {
			let entries = try fileManager.contentsOfDirectory(atPath: url.path)
			return !entries.isEmpty
		} catch {
			return false
		}
	}
}
