// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

/// Snapshot of data present in the stable `Arknights Client` installation that a development build
/// can copy or link without modifying the stable install.
package struct DevDataImportSummary: Equatable, Sendable {
	package let hasStablePreferences: Bool
	package let linkedGameRegions: [GameRegion]
	package let hasStableRuntimesOrEnvironments: Bool
	package let hasStableArtworkOrPlaytime: Bool

	package init(
		hasStablePreferences: Bool,
		linkedGameRegions: [GameRegion],
		hasStableRuntimesOrEnvironments: Bool,
		hasStableArtworkOrPlaytime: Bool
	) {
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

	package var errorDescription: String? {
		switch self {
		case .copyFailed(let item, let reason):
			String(localized: "Could not copy \(item) from Arknights Client: \(reason)")
		}
	}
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
		fileManager: FileManager = .default
	) -> DevDataImportSummary {
		let hasPreferences = hasPersistedPreferences(in: stableDefaults)
		let linkedRegions = existingGameDirectories(
			stablePaths: stablePaths,
			stableDefaults: stableDefaults,
			fileManager: fileManager
		).map(\.region)

		let environmentsDirectory = stablePaths.applicationSupportRoot.appending(
			path: "Environments",
			directoryHint: .isDirectory
		)
		let hasRuntimesOrEnvironments =
			directoryHasEntries(stablePaths.runtimeRoot, fileManager: fileManager)
			|| directoryHasEntries(environmentsDirectory, fileManager: fileManager)
			|| fileManager.fileExists(atPath: stablePaths.runtimeSelectionFile.path)

		let hasArtworkOrPlaytime =
			directoryHasEntries(stablePaths.artworkDirectory, fileManager: fileManager)
			|| fileManager.fileExists(atPath: stablePaths.playtimeStatistics.path)

		return DevDataImportSummary(
			hasStablePreferences: hasPreferences,
			linkedGameRegions: linkedRegions,
			hasStableRuntimesOrEnvironments: hasRuntimesOrEnvironments,
			hasStableArtworkOrPlaytime: hasArtworkOrPlaytime
		)
	}

	/// Returns true when a packaged dev build should offer to import from the stable install:
	/// on first launch, and whenever a newer dev build stamp is opened.
	package static func shouldPromptOnLaunch(
		buildProfile: AppBuildProfile,
		devDefaults: UserDefaults,
		summary: DevDataImportSummary
	) -> Bool {
		guard buildProfile.isPackagedDevelopment,
			let buildStamp = buildProfile.developmentInfo?.buildStamp,
			summary.hasImportableData
		else {
			return false
		}
		let lastPrompted = devDefaults.string(
			forKey: LauncherPreferencesStore.Key.devLastPromptedBuildStamp
		)
		return lastPrompted != buildStamp
	}

	/// Returns true when the dev build has already been prompted before (i.e. this is a dev upgrade).
	package static func hasExistingDevState(devDefaults: UserDefaults) -> Bool {
		devDefaults.string(forKey: LauncherPreferencesStore.Key.devLastPromptedBuildStamp) != nil
	}

	/// Marks the current dev build stamp as handled so the prompt will not repeat until the next build.
	package static func recordPromptHandled(
		buildProfile: AppBuildProfile,
		devDefaults: UserDefaults
	) {
		guard let buildStamp = buildProfile.developmentInfo?.buildStamp else { return }
		devDefaults.set(buildStamp, forKey: LauncherPreferencesStore.Key.devLastPromptedBuildStamp)
	}

	/// Copies selected settings and files from stable into dev on the concurrent executor.
	@concurrent
	package static func importFromStable(
		stablePaths: AppPaths,
		devPaths: AppPaths,
		stableSuiteName: String = AppPaths.stableBundleIdentifier,
		devSuiteName: String?,
		options: DevDataImportOptions
	) async throws -> DevDataImportResult {
		let stableDefaults = UserDefaults(suiteName: stableSuiteName)
		let devDefaults = devSuiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
		return try importFromStableSync(
			stablePaths: stablePaths,
			devPaths: devPaths,
			stableDefaults: stableDefaults,
			devDefaults: devDefaults,
			options: options
		)
	}

	/// Synchronous implementation used directly by unit tests and `importFromStable(...)`.
	package static func importFromStableSync(
		stablePaths: AppPaths,
		devPaths: AppPaths,
		stableDefaults: UserDefaults?,
		devDefaults: UserDefaults,
		options: DevDataImportOptions,
		fileManager: FileManager = .default
	) throws -> DevDataImportResult {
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

		if options.copyArtworkAndPlaytime {
			try copyItemIfPresent(
				from: stablePaths.artworkDirectory,
				to: devPaths.artworkDirectory,
				label: String(localized: "custom artwork"),
				fileManager: fileManager
			)
			try copyItemIfPresent(
				from: stablePaths.themeCache,
				to: devPaths.themeCache,
				label: String(localized: "theme cache"),
				fileManager: fileManager
			)
		}

		var clonedRuntimes = false
		var clonedEnvironments = false
		if options.cloneRuntimesAndEnvironments {
			// On APFS volumes, `FileManager.copyItem` uses instant Copy-on-Write cloning, so
			// runtimes and Wine prefixes take negligible extra space while staying isolated.
			clonedRuntimes = try copyItemIfPresent(
				from: stablePaths.runtimeRoot,
				to: devPaths.runtimeRoot,
				label: String(localized: "runtimes"),
				fileManager: fileManager
			)
			let copiedSelection = try copyItemIfPresent(
				from: stablePaths.runtimeSelectionFile,
				to: devPaths.runtimeSelectionFile,
				label: String(localized: "runtime selection"),
				fileManager: fileManager
			)
			clonedRuntimes = clonedRuntimes || copiedSelection

			let stableEnvironments = stablePaths.applicationSupportRoot.appending(
				path: "Environments",
				directoryHint: .isDirectory
			)
			let devEnvironments = devPaths.applicationSupportRoot.appending(
				path: "Environments",
				directoryHint: .isDirectory
			)
			clonedEnvironments = try copyItemIfPresent(
				from: stableEnvironments,
				to: devEnvironments,
				label: String(localized: "game environments"),
				fileManager: fileManager
			)
		}

		// Last, so a failed import never leaves a replaced file for the running app to overwrite.
		if options.copyArtworkAndPlaytime {
			try copyItemIfPresent(
				from: stablePaths.playtimeStatistics,
				to: devPaths.playtimeStatistics,
				label: String(localized: "playtime statistics"),
				fileManager: fileManager
			)
		}

		return DevDataImportResult(
			copiedPreferenceCount: copiedPreferenceCount,
			linkedGameRegions: linkedRegions,
			clonedRuntimes: clonedRuntimes,
			clonedEnvironments: clonedEnvironments
		)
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

	@discardableResult
	private static func copyItemIfPresent(
		from source: URL,
		to destination: URL,
		label: String,
		fileManager: FileManager
	) throws -> Bool {
		guard fileManager.fileExists(atPath: source.path) else { return false }
		do {
			try fileManager.createDirectory(
				at: destination.deletingLastPathComponent(),
				withIntermediateDirectories: true
			)
			if fileManager.fileExists(atPath: destination.path) {
				try fileManager.removeItem(at: destination)
			}
			try fileManager.copyItem(at: source, to: destination)
			return true
		} catch {
			throw DevDataImportError.copyFailed(
				item: label,
				reason: error.localizedDescription
			)
		}
	}
}
