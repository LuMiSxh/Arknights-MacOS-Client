// SPDX-License-Identifier: MPL-2.0

import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsCore
@testable import ArknightsGameInstallation

@MainActor
struct InstallationRecoveryTests {
	@Test
	func partialInstallCanBeUninstalledOnlyWhileIdle() throws {
		let fixture = try makeInstallationFixture(region: .global)
		defer { fixture.storage.remove() }
		#expect(!fixture.controller.canUninstallGame)

		fixture.controller.installPresence = .installed(version: "1.0.0")
		#expect(fixture.controller.canUninstallGame)
		fixture.controller.installPresence = .partialDownload
		#expect(fixture.controller.canUninstallGame)

		fixture.controller.lifecycle.simulateActivity(.installing(id: UUID(), stage: .downloading))
		#expect(!fixture.controller.canUninstallGame)
		fixture.controller.lifecycle.simulateActivity(
			.runningGame(sessionID: UUID(), processIdentifier: 42))
		#expect(!fixture.controller.canUninstallGame)

		fixture.controller.lifecycle.simulateActivity(.idle)
		let failureID = UUID()
		fixture.controller.presentInstallationFailure(
			InstallerError.checksumMismatch(path: "test", expected: "a", actual: "b"),
			id: failureID,
			operation: .uninstall,
			region: .global
		)
		#expect(fixture.controller.retryUninstallFailure(id: failureID))
	}

	@Test
	func aRegionSwitchWaitsOnlyForAGameDownloadOrLaunch() throws {
		let fixture = try makeInstallationFixture(region: .global)
		defer { fixture.storage.remove() }

		fixture.controller.lifecycle.simulateActivity(
			.maintaining(.updatingGameEnvironments))
		#expect(fixture.controller.selectRegion(.japan))
		#expect(fixture.controller.region == .japan)

		fixture.controller.lifecycle.simulateActivity(
			.installing(id: UUID(), stage: .downloading))
		#expect(!fixture.controller.selectRegion(.global))
		#expect(fixture.controller.region == .japan)
	}

	@Test
	func obsoleteFileMigrationRunsForEveryConfiguredInstall() async throws {
		let fixture = try makeInstallationFixture(region: .global)
		defer { fixture.storage.remove() }
		let directories = [GameRegion.global, .chinaBilibili].map {
			fixture.controller.paths.gameInstall(for: $0)
		}
		for directory in directories {
			try FileManager.default.createDirectory(
				at: directory, withIntermediateDirectories: true)
			try Data().write(to: directory.appending(path: "Arknights.exe"))
			try Data().write(
				to: directory.appending(path: AppConstants.Game.installedStateFileName))
		}

		await fixture.controller.migrateObsoleteGameFiles()

		let cleaned = await fixture.installer.requestedCleanupDirectories()
		#expect(Set(cleaned) == Set(directories))
	}

	@Test
	func staleStateRefreshIsNotPublishedAfterRegionChange() async throws {
		let gate = StateLoaderGate()
		let fixture = try makeInstallationFixture(
			region: .global,
			stateLoader: { _ in
				await gate.wait()
				return InstallationStateSnapshot(
					installPresence: .installed(version: "1.0.0"),
					installedRegions: [.global], diagnostic: nil)
			})
		defer { fixture.storage.remove() }
		let refresh = fixture.controller.updateInstalledState()
		#expect(fixture.controller.selectRegion(.japan))
		await gate.open()
		await refresh.value

		#expect(!fixture.controller.isInstalled)
		#expect(fixture.controller.installedVersion == nil)
		#expect(fixture.controller.installedRegions.isEmpty)
	}

	@Test
	func aFailedFirstStateReadStopsAwaitingTheInstalledState() async throws {
		let fixture = try makeInstallationFixture(
			region: .global,
			stateLoader: { _ in throw CocoaError(.fileReadUnknown) })
		defer { fixture.storage.remove() }
		#expect(fixture.controller.isAwaitingInstalledState)

		await fixture.controller.updateInstalledState().value

		#expect(!fixture.controller.isAwaitingInstalledState)
	}

	@Test
	func theFirstLoadWithoutServersNotifiesTheObserverOnce() async throws {
		let fixture = try makeInstallationFixture(
			region: .global,
			stateLoader: { _ in
				InstallationStateSnapshot(
					installPresence: .absent, installedRegions: [], diagnostic: nil)
			})
		defer { fixture.storage.remove() }
		var notifications = 0
		fixture.controller.onInstalledRegionsChanged = { notifications += 1 }

		await fixture.controller.updateInstalledState().value
		await fixture.controller.updateInstalledState().value

		#expect(notifications == 1)
		#expect(fixture.controller.hasLoadedInstalledRegions)
	}
}

private actor StateLoaderGate {
	private var continuation: CheckedContinuation<Void, Never>?
	private var isOpen = false

	func wait() async {
		guard !isOpen else { return }
		await withCheckedContinuation { continuation = $0 }
	}

	func open() {
		isOpen = true
		continuation?.resume()
		continuation = nil
	}
}

@MainActor
private struct InstallationFixture {
	let controller: InstallationController
	let installer: ControllableInstaller
	let preferences: LauncherPreferencesStore
	/// The test removes this in a `defer`.
	let storage: TemporaryDirectory
}

@MainActor
private func makeInstallationFixture(
	region: GameRegion,
	stateLoader: InstallationController.StateLoader? = nil
) throws -> InstallationFixture {
	let storage = try TemporaryDirectory("InstallationRecoveryTests")
	let root = storage.url
	let paths = AppPaths(
		applicationSupportDirectory: root.appending(path: "Support", directoryHint: .isDirectory),
		cachesDirectory: root.appending(path: "Caches", directoryHint: .isDirectory),
		libraryDirectory: root.appending(path: "Library", directoryHint: .isDirectory)
	)
	let preferences = LauncherPreferencesStore(
		defaults: makeIsolatedDefaults().defaults, themeCacheURL: paths.themeCache)
	let log = LauncherLog(fileURL: paths.launcherLogFile)
	let lifecycle = LauncherLifecycleStore(log: log)
	let installer = ControllableInstaller()
	let controller = InstallationController(
		lifecycle: lifecycle,
		installer: installer,
		paths: paths,
		preferences: preferences,
		log: log,
		region: region,
		stateLoader: stateLoader
	)
	controller.configuration = testGameConfiguration
	return InstallationFixture(
		controller: controller, installer: installer, preferences: preferences, storage: storage)
}

private let testGameConfiguration = GameConfiguration(
	gameLatestVersion: "2.0.0",
	gameLatestFilePath: "game.zip",
	gameStartExeName: "Arknights",
	gameStartParams: []
)
