// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameInstallation
import ArknightsInfrastructure
import Foundation
import Observation

/// Owns the launch, monitoring, and prefix-wide shutdown lifecycle for Arknights: Endfield.
///
/// Enforces the ARM64-only runtime requirement (`EndfieldRuntimeSupport`), prepares the isolated
/// Endfield Wine prefix with `stepministrator.exe` and GRYPHLINK's `Games.exe`, and keeps the
/// lifecycle lease until `wineserver -w` confirms prefix-wide shutdown.
@MainActor
@Observable
package final class EndfieldSessionController {
	struct ActiveSession {
		let id: UUID
		// Ends only after prefix-wide shutdown completes.
		let lease: ActivityLease
		let runtime: any EndfieldRuntimeDriving
		let spawnGate: WineProcessSpawnGate
		let prefixDirectory: URL
		var usesGameMode: Bool
		var isStopInFlight = false
		var pendingFailure: (any Error)?
		var launchTask: Task<Void, Never>?
		var monitorTask: Task<Void, Never>?

		func cancelTasks() {
			launchTask?.cancel()
			monitorTask?.cancel()
		}
	}

	let lifecycle: LauncherLifecycleStore
	let settings: LauncherPreferencesController
	let paths: AppPaths
	let log: LauncherLog
	let starterInstaller: GryphlinkStarterInstaller
	let playtimeStatistics: EndfieldPlaytimeStatisticsController?
	let clock: any Clock<Duration>
	let gameModeChain = GameModeChain()
	private let runtimeAccess: RuntimeAccess
	private let runtimeProvider: @MainActor () throws -> any EndfieldRuntimeDriving
	let serverProvider: @MainActor () -> EndfieldServer
	private let installDirectoryProvider: @MainActor () -> URL
	var session: ActiveSession?
	private var pendingLaunchID: UUID?
	// Separate from `isStopInFlight`: quitting must still kill the prefix while a stop awaits wineserver.
	var applicationTerminationRequested = false

	package var isGameActive: Bool {
		session != nil
	}

	package var isSupportedOnThisMac: Bool {
		runtimeAccess.allows(.arm)
	}

	package init(
		lifecycle: LauncherLifecycleStore,
		settings: LauncherPreferencesController,
		paths: AppPaths,
		log: LauncherLog,
		starterInstaller: GryphlinkStarterInstaller = GryphlinkStarterInstaller(),
		playtimeStatistics: EndfieldPlaytimeStatisticsController? = nil,
		runtimeAccess: RuntimeAccess = RuntimeAccess(),
		serverProvider: @escaping @MainActor () -> EndfieldServer = { .global },
		installDirectoryProvider: @escaping @MainActor () -> URL
	) {
		self.lifecycle = lifecycle
		self.settings = settings
		self.paths = paths
		self.log = log
		self.starterInstaller = starterInstaller
		self.playtimeStatistics = playtimeStatistics
		self.runtimeAccess = runtimeAccess
		self.serverProvider = serverProvider
		self.installDirectoryProvider = installDirectoryProvider
		self.clock = ContinuousClock()
		self.runtimeProvider = {
			try GameSessionController.discoverRuntime(
				paths: paths, lane: .arm, compatibilityManager: GameCompatibilityManager(log: log))
		}
	}

	/// Test seam: substitutes the runtime and the window-wait clock.
	init(
		lifecycle: LauncherLifecycleStore,
		settings: LauncherPreferencesController,
		paths: AppPaths,
		log: LauncherLog,
		clock: any Clock<Duration>,
		runtimeProvider: @escaping @MainActor () throws -> any EndfieldRuntimeDriving,
		installDirectoryProvider: @escaping @MainActor () -> URL
	) {
		self.lifecycle = lifecycle
		self.settings = settings
		self.paths = paths
		self.log = log
		self.starterInstaller = GryphlinkStarterInstaller()
		self.playtimeStatistics = nil
		self.runtimeAccess = RuntimeAccess(
			macOSVersion: OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0)
		)
		self.serverProvider = { .global }
		self.installDirectoryProvider = installDirectoryProvider
		self.clock = clock
		self.runtimeProvider = runtimeProvider
	}

	isolated deinit {
		session?.cancelTasks()
	}

	package func launch() {
		guard lifecycle.activity == .idle, pendingLaunchID == nil else { return }
		guard runtimeAccess.allows(.arm) else {
			lifecycle.show(
				GameRuntimeError.runtimeConfiguration(
					"Arknights: Endfield requires macOS 26.5 or later on Apple Silicon."))
			return
		}
		let gameDirectory = installDirectoryProvider()
		let executable = gameDirectory.appending(path: AppConstants.Endfield.executableName)
		guard FileManager.default.fileExists(atPath: executable.path) else {
			lifecycle.show(GameRuntimeError.gameNotInstalled(executable))
			return
		}
		let runtime: any EndfieldRuntimeDriving
		do {
			runtime = try runtimeProvider()
		} catch {
			lifecycle.show(error)
			return
		}
		guard let support = runtime.endfieldSupport else {
			lifecycle.show(
				GameRuntimeError.runtimeConfiguration(
					"Update the ARM64 runtime to launch Arknights: Endfield."))
			return
		}

		let sessionID = UUID()
		guard
			let lease = lifecycle.begin(
				.launchingGame(sessionID: sessionID, processIdentifier: nil))
		else { return }
		lifecycle.setStatus(.startingGame)
		let server = serverProvider()
		let request = LaunchRequest(
			sessionID: sessionID,
			support: support,
			server: server,
			gameDirectory: gameDirectory,
			prefixDirectory: paths.endfieldWinePrefix(for: server, lane: .arm),
			disabledPatches: settings.endfield.disabledRuntimePatches,
			retinaMode: settings.endfield.retinaMode,
			usesStepministrator: settings.endfield.usesStepministrator,
			launchesThroughOfficialStarter: settings.endfield.launchesThroughOfficialStarter,
			usesHUD: settings.endfield.usesMetalPerformanceHUD,
			usesGameMode: settings.endfield.usesGameMode,
			debugLogging: settings.debugLoggingEnabled
		)
		let spawnGate = WineProcessSpawnGate()
		var active = ActiveSession(
			id: sessionID,
			lease: lease,
			runtime: runtime,
			spawnGate: spawnGate,
			prefixDirectory: request.prefixDirectory,
			usesGameMode: request.usesGameMode
		)
		pendingLaunchID = sessionID
		active.launchTask = Task { [weak self] in
			guard let self else { return }
			await self.runLaunch(request, runtime: runtime, spawnGate: spawnGate)
			if pendingLaunchID == sessionID { pendingLaunchID = nil }
		}
		session = active
	}

	package func stopGame() {
		guard let active = session, !active.isStopInFlight else { return }
		active.spawnGate.denyFurtherSpawns()
		_ = lifecycle.update(
			active.lease,
			to: .stoppingGame(
				sessionID: active.id,
				processIdentifier: lifecycle.activity.gameProcessIdentifier))
		lifecycle.setStatus(.stoppingGame)
		active.cancelTasks()
		let sessionID = active.id
		session?.monitorTask = Task { [weak self] in
			await self?.stopAndFinish(sessionID: sessionID)
		}
	}
}
