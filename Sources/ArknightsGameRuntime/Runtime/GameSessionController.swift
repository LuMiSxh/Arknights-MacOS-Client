// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameInstallation
import Foundation
import Observation

enum GameProcessExitAction: Equatable {
	case ignore
	case startupFailure
	case gameExited
}

struct GameSessionTerminalFailure {
	let error: any Error
	let operation: SupportOperation
	let blocksGameLaunch: Bool
}

package struct GameSessionEndOutcome: Equatable, Sendable {
	package let hadFailure: Bool

	package init(hadFailure: Bool) {
		self.hadFailure = hadFailure
	}
}

/// Owns Wine discovery, launch, process monitoring, and prefix maintenance.
@MainActor
@Observable
package final class GameSessionController {
	package var runtimeName: String? {
		get { lifecycle.state.readiness.runtimeName }
		set { lifecycle.state.readiness.runtimeName = newValue }
	}
	/// nil until discovery finishes. Settings reads it to explain a fallback before a launch.
	package internal(set) var metalFXSpatialUpscalingSupported: Bool?
	/// Receives the details of the discovered runtime, or nil when none is installed. The shell
	/// owns the Wine runtime, so the composition root points this at `RuntimeSelectionController`.
	@ObservationIgnored package var onInstalledRuntimeChanged: (InstalledRuntimeDetails?) -> Void =
		{ _ in }
	/// Fires after a game session finishes cleanup, SDK log collection, and Game Mode teardown.
	@ObservationIgnored package var onGameSessionEnded: (GameSessionEndOutcome) -> Void = { _ in }
	package var isGameActive: Bool { lifecycle.activity.isGameActive }
	var activeGameSessionID: UUID? { lifecycle.activity.activeGameSessionID }
	package var canStopGame: Bool { Self.canStopGame(for: lifecycle.activity) }
	/// True while a launch has claimed a click but has no session yet, or a session owns the runtime.
	package var isLaunchPendingOrActive: Bool {
		pendingLaunchID != nil || lifecycle.activity.isGameActive
	}
	package var canLaunch: Bool {
		!applicationTerminationRequested
			&& installation.isInstalled && runtimeName != nil
			&& intelTranslation.allowsWine
			&& (lifecycle.activity == .idle || isYieldingMaintenance)
	}
	/// Background game environment updates give way to a launch instead of blocking it.
	var isYieldingMaintenance: Bool {
		lifecycle.activity == .maintaining(.updatingGameEnvironments)
	}

	let lifecycle: LauncherLifecycleStore
	let installation: InstallationController
	let settings: LauncherPreferencesController
	let intelTranslation: IntelTranslationController
	package let paths: AppPaths
	let log: LauncherLog
	let gameCompatibilityManager: GameCompatibilityManager
	/// Shared with the background refresh, which adds the folders it could not stop.
	package let unstoppedPrefixes: UnstoppedPrefixes
	let playtimeStatistics: any PlaytimeRecording
	let graphicsDiagnosticsEnabled: Bool
	@ObservationIgnored package var customGameIconURL: () -> URL? = { nil }
	/// Sets the Finder icon of the loader bundle. AppKit work stays in the composition root.
	@ObservationIgnored package var applyLoaderIcon: (URL) throws -> Void = { _ in }
	@ObservationIgnored var runtimeSessionControllerProvider:
		@MainActor () throws -> any WineRuntimeSessionControlling
	/// Names the pinned runtime for the launch preflight.
	@ObservationIgnored var runtimeConfiguration: @Sendable () throws -> RuntimeConfiguration = {
		try RuntimeConfiguration.bundled()
	}
	/// Resolves the selected lane when an operation starts. Callers capture the result so one
	/// launch never switches runtimes midway.
	@ObservationIgnored var currentRuntimeLane: @MainActor () -> RuntimeLane
	@ObservationIgnored var session: ActiveGameSession?
	@ObservationIgnored var applicationTerminationRequested = false
	/// Cancels background maintenance and returns once it released the launcher. Set by the composition root.
	@ObservationIgnored package var yieldMaintenanceToLaunch: @MainActor () async -> Void = {}
	/// Orders Game Mode requests: each one awaits the previous one, so `off` never overtakes `on`.
	@ObservationIgnored var gameModeChain: Task<Void, Never>?
	// Launch that passed the click guard but has no session yet. Blocks a second launch.
	@ObservationIgnored var pendingLaunchID: UUID?
	var gameRunningSince: Date?
	var sessionLease: ActivityLease? { session?.lease }
	package var activeGameRegion: GameRegion? { session?.region }

	package init(
		lifecycle: LauncherLifecycleStore,
		installation: InstallationController,
		settings: LauncherPreferencesController,
		intelTranslation: IntelTranslationController,
		paths: AppPaths,
		log: LauncherLog,
		gameCompatibilityManager: GameCompatibilityManager,
		playtimeStatistics: any PlaytimeRecording,
		graphicsDiagnosticsEnabled: Bool,
		runtimeLane: (@MainActor () -> RuntimeLane)? = nil
	) {
		self.lifecycle = lifecycle
		self.installation = installation
		self.settings = settings
		self.intelTranslation = intelTranslation
		self.paths = paths
		self.log = log
		self.gameCompatibilityManager = gameCompatibilityManager
		unstoppedPrefixes = UnstoppedPrefixes(log: log)
		let runtimePaths = paths
		let runtimeCompatibility = gameCompatibilityManager
		let laneProvider: @MainActor () -> RuntimeLane = runtimeLane ?? { paths.runtimeLane }
		self.currentRuntimeLane = laneProvider
		runtimeSessionControllerProvider = {
			try Self.discoverRuntime(
				paths: runtimePaths,
				lane: laneProvider(),
				compatibilityManager: runtimeCompatibility)
		}
		self.playtimeStatistics = playtimeStatistics
		self.graphicsDiagnosticsEnabled = graphicsDiagnosticsEnabled
	}

	isolated deinit {
		session?.cancelTasks()
	}

	static func canStopGame(for activity: LauncherActivity) -> Bool {
		switch activity {
		case .preparingGame, .launchingGame, .runningGame: true
		case .idle, .maintaining, .installing, .stoppingGame: false
		}
	}

	static func directWineProcessExitAction(
		activity: LauncherActivity,
		sessionID: UUID
	) -> GameProcessExitAction {
		guard activity.activeGameSessionID == sessionID else { return .ignore }
		switch activity {
		case .preparingGame, .launchingGame: return .startupFailure
		case .runningGame: return .gameExited
		case .stoppingGame: return .ignore
		case .idle, .maintaining, .installing: return .ignore
		}
	}

	func rememberTerminalFailure(
		_ failure: GameSessionTerminalFailure?,
		for sessionID: UUID
	) {
		guard let failure, session?.id == sessionID else { return }
		session?.pendingTerminalFailure = failure
	}

	func takeTerminalFailure(for sessionID: UUID) -> GameSessionTerminalFailure? {
		guard session?.id == sessionID else { return nil }
		defer { session?.pendingTerminalFailure = nil }
		return session?.pendingTerminalFailure
	}
}
