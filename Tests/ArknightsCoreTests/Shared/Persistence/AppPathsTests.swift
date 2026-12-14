// SPDX-License-Identifier: MPL-2.0

import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsCore

private final class FailingCacheEnumerationFileManager: FileManager {
	override func contentsOfDirectory(
		at url: URL,
		includingPropertiesForKeys keys: [URLResourceKey]? = nil,
		options mask: FileManager.DirectoryEnumerationOptions = []
	) throws -> [URL] {
		throw CocoaError(.fileReadNoPermission)
	}
}

@Test
func winePrefixesFollowRegionOwnershipAndCacheEnumerationFailsLoudly() throws {
	let temporary = try TemporaryDirectory("AppPathsTests")
	defer { temporary.remove() }
	let root = temporary.url
	let paths = AppPaths(
		applicationSupportDirectory: root.appending(path: "Support"),
		cachesDirectory: root.appending(path: "Caches"),
		libraryDirectory: root.appending(path: "Library")
	)
	#expect(paths.winePrefix(for: .chinaBilibili) == paths.winePrefix(for: .china))
	#expect(paths.winePrefix(for: .taiwan) == paths.winePrefix(for: .gryphline))

	let missingPrefix = root.appending(path: "MissingCacheUsers", directoryHint: .isDirectory)
	#expect(try AppPaths.gameCacheDirectories(winePrefix: missingPrefix).isEmpty)
	#expect(throws: AppPathsError.self) {
		try AppPaths.gameCacheDirectories(
			winePrefix: root.appending(path: "Unreadable", directoryHint: .isDirectory),
			fileManager: FailingCacheEnumerationFileManager()
		)
	}
}

@Test
func runtimeLanesUseSeparateWinePrefixes() throws {
	let temporary = try TemporaryDirectory("AppPathsLaneTests")
	defer { temporary.remove() }
	let root = temporary.url
	func paths(_ lane: RuntimeLane) -> AppPaths {
		AppPaths(
			applicationSupportDirectory: root.appending(path: "Support"),
			cachesDirectory: root.appending(path: "Caches"),
			libraryDirectory: root.appending(path: "Library"),
			runtimeSelection: RuntimeSelection(override: lane)
		)
	}
	let x86 = paths(.x86)
	let arm = paths(.arm)

	#expect(x86.winePrefix(for: .yostar).lastPathComponent == "yostar-x86")
	#expect(arm.winePrefix(for: .yostar).lastPathComponent == "yostar-arm")
	#expect(x86.winePrefix(for: .yostar) != arm.winePrefix(for: .yostar))
	#expect(x86.winePrefix(for: .china) != arm.winePrefix(for: .china))
	#expect(x86.winePrefix(for: .taiwan) != arm.winePrefix(for: .taiwan))
	#expect(x86.gameInstall(for: .global) == arm.gameInstall(for: .global))
	#expect(x86.winePrefix(for: .global, lane: .arm) == arm.winePrefix(for: .yostar))
}

@Test
func endfieldLocationsAreSeparateFromEveryArknightsLocation() throws {
	let temporary = try TemporaryDirectory("AppPathsEndfieldTests")
	defer { temporary.remove() }
	let paths = AppPaths(
		applicationSupportDirectory: temporary.url.appending(path: "Support"),
		cachesDirectory: temporary.url.appending(path: "Caches"),
		libraryDirectory: temporary.url.appending(path: "Library"),
		runtimeSelection: RuntimeSelection(override: .arm)
	)
	let support = paths.applicationSupportRoot

	#expect(
		paths.endfieldGameInstall(for: .global)
			== support.appending(path: "Games/endfield-global", directoryHint: .isDirectory))
	#expect(
		paths.endfieldWinePrefix(for: .global, lane: .arm)
			== support.appending(
				path: "Environments/endfield-gryphline-arm", directoryHint: .isDirectory))
	#expect(paths.gameInstall(for: .global).lastPathComponent == "global")
	#expect(paths.winePrefix(for: .gryphline).lastPathComponent == "gryphline-arm")
	#expect(paths.customArtwork(for: .arknights) == paths.customArtwork)
	#expect(paths.customArtwork(for: .endfield) != paths.customArtwork(for: .arknights))
	#expect(paths.customVideo(.mp4, for: .endfield) != paths.customVideo(.mp4, for: .arknights))
	#expect(paths.customVideoPoster(for: .endfield) != paths.customVideoPoster(for: .arknights))
	#expect(
		paths.endfieldDownloadsDirectory(for: .global)
			== support.appending(path: "Downloads/endfield-global", directoryHint: .isDirectory))
	#expect(
		paths.endfieldInstallStateFile(for: .global, version: "1.7.2")
			== support.appending(path: "State/endfield-global/install-1.7.2.json"))
}

@Test
func runtimeStorePathsUseTheirDocumentedNames() throws {
	let temporary = try TemporaryDirectory("AppPathsRuntimeTests")
	defer { temporary.remove() }
	let paths = AppPaths(applicationSupportDirectory: temporary.url)

	#expect(paths.runtimeRoot.lastPathComponent == "Runtimes")
	#expect(paths.runtimeDownloadsDirectory.lastPathComponent == "Downloads")
	#expect(paths.runtimeStagingRoot.lastPathComponent == ".staging")
	#expect(paths.runtimeSelectionFile.lastPathComponent == "runtime-selection.json")
	#expect(
		paths.runtimeVersionDirectory(for: .x86, version: "1.0.0").lastPathComponent
			== "x86-1.0.0")
}

@Test
func missingSelectionUsesTheOSDefaultWhateverTheRuntimeTreesHold() throws {
	let temporary = try TemporaryDirectory("AppPathsDefaultLaneTests")
	defer { temporary.remove() }
	let support = temporary.url.appending(path: "Support", directoryHint: .isDirectory)
	let applicationSupport = support.appending(
		path: AppPaths.bundleIdentifier, directoryHint: .isDirectory)
	let armRuntime = applicationSupport.appending(
		path: "Runtimes/arm-2.0.0", directoryHint: .isDirectory)
	try FileManager.default.createDirectory(at: armRuntime, withIntermediateDirectories: true)
	try Data(#"{"architecture":"arm"}"#.utf8).write(
		to: armRuntime.appending(path: "RUNTIME.json"))

	let paths = AppPaths(
		applicationSupportDirectory: support,
		runtimeAccess: RuntimeAccess(
			macOSVersion: OperatingSystemVersion(
				majorVersion: 27, minorVersion: 0, patchVersion: 0))
	)

	#expect(paths.runtimeLane == .arm)
	#expect(paths.winePrefix(for: .yostar).lastPathComponent == "yostar-arm")
	#expect(paths.installedRuntimeVersion(for: .arm) == nil)
}
