// SPDX-License-Identifier: MPL-2.0

import ArknightsTestSupport
import Foundation
import Synchronization
import Testing

@testable import ArknightsCore
@testable import ArknightsLauncherServices

/// Copies only part of the Wine environments, then fails, as a full disk would.
private final class FailingEnvironmentCopy: FileManager {
	override func copyItem(at source: URL, to destination: URL) throws {
		guard source.lastPathComponent == "Environments" else {
			return try super.copyItem(at: source, to: destination)
		}
		try createDirectory(at: destination, withIntermediateDirectories: true)
		try Data("partial".utf8).write(to: destination.appending(path: "partial"))
		throw CocoaError(.fileWriteOutOfSpace)
	}
}

/// Fails the rename that moves the staged environments into place.
private final class FailingEnvironmentSwap: FileManager {
	override func moveItem(at source: URL, to destination: URL) throws {
		guard !source.lastPathComponent.hasPrefix(".Environments.import-staging-") else {
			throw CocoaError(.fileWriteUnknown)
		}
		try super.moveItem(at: source, to: destination)
	}
}

extension DevDataImportBlockers {
	static let clear = DevDataImportBlockers(
		isReleaseAppRunning: { false }, isWineServerRunning: { _ in false })
}

private struct ImportFixture {
	let temporary: TemporaryDirectory
	let stable: AppPaths
	let dev: AppPaths
	let stableSuite = "com.lumisxh.arknights-client.test.\(UUID().uuidString)"
	let devSuite = "com.lumisxh.arknights-client.test.\(UUID().uuidString)"
	let stableDefaults: UserDefaults
	let devDefaults: UserDefaults

	init() throws {
		let temporary = try TemporaryDirectory("DevDataImportSafety")
		func paths(_ bundleIdentifier: String) -> AppPaths {
			AppPaths(
				bundleIdentifier: bundleIdentifier,
				applicationSupportDirectory: temporary.url.appending(path: "Support"),
				cachesDirectory: temporary.url.appending(path: "Caches"),
				libraryDirectory: temporary.url.appending(path: "Library"))
		}
		self.temporary = temporary
		stable = paths(AppPaths.stableBundleIdentifier)
		dev = paths(AppPaths.developmentBundleIdentifier)
		stableDefaults = try #require(UserDefaults(suiteName: stableSuite))
		devDefaults = try #require(UserDefaults(suiteName: devSuite))
		try write("release", to: stableRegistry)
		try write("release-art", to: stable.artworkDirectory.appending(path: "hero.png"))
		stableDefaults.set(
			true, forKey: LauncherPreferencesStore.Key.showsServerResetCountdown.name)
		try write("dev-login", to: devRegistry)
		try write("dev-art", to: dev.artworkDirectory.appending(path: "hero.png"))
	}

	var stableRegistry: URL {
		stable.winePrefix(for: .yostar, lane: .arm).appending(path: "user.reg")
	}
	var devRegistry: URL { dev.winePrefix(for: .yostar, lane: .arm).appending(path: "user.reg") }

	func expectDevDataUnchanged() throws {
		#expect(try String(contentsOf: devRegistry, encoding: .utf8) == "dev-login")
		#expect(
			try String(
				contentsOf: dev.artworkDirectory.appending(path: "hero.png"), encoding: .utf8)
				== "dev-art")
		#expect(
			devDefaults.object(forKey: LauncherPreferencesStore.Key.showsServerResetCountdown.name)
				== nil)
		let support = try FileManager.default.contentsOfDirectory(
			atPath: dev.applicationSupportRoot.path)
		#expect(support.sorted() == ["Artwork", "Environments"])
	}

	func remove() {
		stableDefaults.removePersistentDomain(forName: stableSuite)
		devDefaults.removePersistentDomain(forName: devSuite)
		temporary.remove()
	}

	private func write(_ text: String, to url: URL) throws {
		try FileManager.default.createDirectory(
			at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
		try Data(text.utf8).write(to: url)
	}
}

@Test
func aFailedCopyLeavesTheDevelopmentDataAsItWas() throws {
	let fixture = try ImportFixture()
	defer { fixture.remove() }

	#expect(throws: DevDataImportError.self) {
		try DevDataImportService.importFromStableSync(
			stablePaths: fixture.stable,
			devPaths: fixture.dev,
			stableDefaults: fixture.stableDefaults,
			devDefaults: fixture.devDefaults,
			options: DevDataImportOptions(),
			blockers: .clear,
			fileManager: FailingEnvironmentCopy())
	}

	try fixture.expectDevDataUnchanged()
}

@Test
func aFailedSwapRestoresWhatWasAlreadyReplaced() throws {
	let fixture = try ImportFixture()
	defer { fixture.remove() }

	#expect(throws: DevDataImportError.self) {
		try DevDataImportService.importFromStableSync(
			stablePaths: fixture.stable,
			devPaths: fixture.dev,
			stableDefaults: fixture.stableDefaults,
			devDefaults: fixture.devDefaults,
			options: DevDataImportOptions(),
			blockers: .clear,
			fileManager: FailingEnvironmentSwap())
	}

	try fixture.expectDevDataUnchanged()
}

enum ImportBlocker: CaseIterable {
	case releaseApp, releasePrefix, developmentPrefix
}

@Test(arguments: ImportBlocker.allCases)
func aRunningReleaseAppOrWineServerBlocksTheImport(blocker: ImportBlocker) throws {
	let fixture = try ImportFixture()
	defer { fixture.remove() }
	let owned: String? =
		switch blocker {
		case .releaseApp: nil
		case .releasePrefix: AppPaths.stableBundleIdentifier
		case .developmentPrefix: AppPaths.developmentBundleIdentifier
		}
	let blockers = DevDataImportBlockers(
		isReleaseAppRunning: { blocker == .releaseApp },
		isWineServerRunning: { prefix in
			owned.map { prefix.pathComponents.contains($0) } ?? false
		})

	#expect(throws: DevDataImportError.self) {
		try DevDataImportService.importFromStableSync(
			stablePaths: fixture.stable,
			devPaths: fixture.dev,
			stableDefaults: fixture.stableDefaults,
			devDefaults: fixture.devDefaults,
			options: DevDataImportOptions(),
			blockers: blockers)
	}

	try fixture.expectDevDataUnchanged()
}

@Test
func aReleaseAppOpenedDuringTheCopyStopsTheSwap() throws {
	let fixture = try ImportFixture()
	defer { fixture.remove() }
	let checks = Mutex(0)
	let blockers = DevDataImportBlockers(
		isReleaseAppRunning: {
			checks.withLock { count in
				count += 1
				return count > 1
			}
		},
		isWineServerRunning: { _ in false })

	#expect(throws: DevDataImportError.self) {
		try DevDataImportService.importFromStableSync(
			stablePaths: fixture.stable,
			devPaths: fixture.dev,
			stableDefaults: fixture.stableDefaults,
			devDefaults: fixture.devDefaults,
			options: DevDataImportOptions(),
			blockers: blockers)
	}

	try fixture.expectDevDataUnchanged()
}

@Test
func aLinkedReleaseFolderIsNotImported() throws {
	let fixture = try ImportFixture()
	defer { fixture.remove() }
	try FileManager.default.removeItem(at: fixture.stable.artworkDirectory)
	try FileManager.default.createSymbolicLink(
		at: fixture.stable.artworkDirectory, withDestinationURL: fixture.temporary.url)

	#expect(throws: DevDataImportError.self) {
		try DevDataImportService.importFromStableSync(
			stablePaths: fixture.stable,
			devPaths: fixture.dev,
			stableDefaults: fixture.stableDefaults,
			devDefaults: fixture.devDefaults,
			options: DevDataImportOptions(),
			blockers: .clear)
	}

	try fixture.expectDevDataUnchanged()
}

@Test
func aLinkedReleaseEnvironmentIsNotImported() throws {
	let fixture = try ImportFixture()
	defer { fixture.remove() }
	try FileManager.default.createSymbolicLink(
		at: fixture.stable.winePrefix(for: .gryphline, lane: .arm),
		withDestinationURL: fixture.temporary.url)

	#expect(throws: DevDataImportError.self) {
		try DevDataImportService.importFromStableSync(
			stablePaths: fixture.stable,
			devPaths: fixture.dev,
			stableDefaults: fixture.stableDefaults,
			devDefaults: fixture.devDefaults,
			options: DevDataImportOptions(),
			blockers: .clear)
	}

	try fixture.expectDevDataUnchanged()
}

@Test
func ownEnvironmentsAreNotPreselectedForReplacement() throws {
	let fixture = try ImportFixture()
	defer { fixture.remove() }

	let summary = DevDataImportService.inspect(
		stablePaths: fixture.stable,
		stableDefaults: fixture.stableDefaults,
		devPaths: fixture.dev,
		devDefaults: fixture.devDefaults)

	#expect(!DevDataImportOptions(recommendedFor: summary).cloneRuntimesAndEnvironments)
}

@Test @MainActor
func theImportHoldsTheLauncherAndRefusesWhileItIsBusy() async throws {
	let fixture = try ImportFixture()
	defer { fixture.remove() }
	let lifecycle = LauncherLifecycleStore(log: LauncherLog(fileURL: fixture.dev.launcherLogFile))
	var activities: [LauncherActivity] = []
	lifecycle.observeActivityChanges { activities.append(lifecycle.activity) }
	func runImport() async throws {
		_ = try await DevDataImportService.importFromStable(
			lifecycle: lifecycle,
			stablePaths: fixture.stable,
			devPaths: fixture.dev,
			stableSuiteName: fixture.stableSuite,
			devSuiteName: fixture.devSuite,
			options: DevDataImportOptions(),
			blockers: .clear)
	}

	let lease = try #require(lifecycle.begin(.maintaining(.uninstalling)))
	await #expect(throws: DevDataImportError.self) { try await runImport() }
	try fixture.expectDevDataUnchanged()
	#expect(lifecycle.activity == .maintaining(.uninstalling))
	lifecycle.end(lease)
	activities = []

	try await runImport()

	#expect(activities == [.maintaining(.importingData), .idle])
	#expect(try String(contentsOf: fixture.devRegistry, encoding: .utf8) == "release")
}
