// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameInstallation
import Foundation

// The game's launch identity, read from the server configuration when the user asks to play.
struct LaunchProfile {
	let executableName: String
	let startArguments: [String]

	static func arknights(configuration: GameConfiguration?) -> LaunchProfile {
		LaunchProfile(
			executableName: configuration?.executableName ?? "Arknights.exe",
			startArguments: configuration?.gameStartParams ?? []
		)
	}
}

// Everything captured when the user asks to play, before the first suspension.
struct LaunchRequest {
	let id: UUID
	let region: GameRegion
	let lane: RuntimeLane
	let profile: LaunchProfile
	let executable: URL
	let prefixDirectory: URL
	let options: GameLaunchOptions
	/// The DXMT cap, or nil when the game keeps its own pacing.
	let frameRateCap: GameFrameRateLimit?
	let usesBatterySaver: Bool
	let disabledRuntimePatches: Set<RuntimePatch>
	let usesDebugLogging: Bool
	let usesHardwareCursor: Bool

	let requestedAt: Date
}

enum LaunchPreflight: Sendable {
	case missingExecutable
	case runtimeUnavailable(any Error)
	// The migration check needs a discovered runtime, so it runs only in this case.
	case ready(runtime: WineRuntime, pendingMigration: Result<Bool, any Error>)
}

// A launch that owns its lease and session. Every later step revalidates `request.id`.
struct LaunchContext {
	let request: LaunchRequest
	let lease: ActivityLease
	let runtime: WineRuntime
}

struct PreparedLaunch {
	let displayConfiguration: WineDisplayConfiguration
	let environment: [String: String]
	let usesNativeFullscreenSpace: Bool
	let screen: GameScreenResolution?
}

extension GameSessionController {
	@concurrent
	static func preflight(
		executable: URL,
		prefixDirectory: URL,
		lane: RuntimeLane,
		paths: AppPaths,
		configuration: @Sendable () throws -> RuntimeConfiguration,
		compatibilityManager: GameCompatibilityManager
	) async -> LaunchPreflight {
		guard FileManager.default.fileExists(atPath: executable.path) else {
			return .missingExecutable
		}
		let runtime: WineRuntime
		do {
			runtime = try Self.discoverRuntime(
				paths: paths, lane: lane, configuration: try configuration(),
				compatibilityManager: compatibilityManager)
		} catch {
			return .runtimeUnavailable(error)
		}
		let migration = Result {
			try runtime.hasPendingMigration(prefixDirectory: prefixDirectory)
		}
		return .ready(runtime: runtime, pendingMigration: migration)
	}

	private func ownsPendingLaunch(_ id: UUID) -> Bool {
		pendingLaunchID == id && lifecycle.activity == .idle && !applicationTerminationRequested
	}

	// Runs the preflight, then claims the lease. Only one launch may be pending at a time.
	func startLaunch(_ request: LaunchRequest) async {
		defer { if pendingLaunchID == request.id { pendingLaunchID = nil } }
		// The pending marker already blocks a restart of the maintenance, so the lease stays free.
		if isYieldingMaintenance { await yieldMaintenanceToLaunch() }
		let preflight = await Self.preflight(
			executable: request.executable,
			prefixDirectory: request.prefixDirectory,
			lane: request.lane,
			paths: paths,
			configuration: runtimeConfiguration,
			compatibilityManager: gameCompatibilityManager
		)
		guard ownsPendingLaunch(request.id) else { return }
		guard let context = beginLease(request, preflight: preflight) else { return }
		session?.launchTask = Task { [weak self] in
			await self?.runLaunch(context)
		}
	}

	// No suspension happens here, so the idle check and the lease claim are atomic.
	private func beginLease(_ request: LaunchRequest, preflight: LaunchPreflight) -> LaunchContext?
	{
		let runtime: WineRuntime
		let pendingMigration: Result<Bool, any Error>
		switch preflight {
		case .missingExecutable:
			presentLaunchFailure(
				GameRuntimeError.gameNotInstalled(request.executable), request: request)
			return nil
		case .runtimeUnavailable(let error):
			runtimeName = nil
			logDiscoveryFailure(error, lane: request.lane)
			presentLaunchFailure(error, operation: .runtimeDiscovery, request: request)
			return nil
		case .ready(let discovered, let migration):
			runtime = discovered
			pendingMigration = migration
		}
		guard lifecycle.state.readiness.intelTranslation.allowsWine else {
			presentLaunchFailure(intelTranslation.launchError, request: request)
			return nil
		}
		let hasPendingMigration: Bool
		switch pendingMigration {
		case .success(let pending):
			hasPendingMigration = pending
		case .failure(let error):
			presentLaunchFailure(error, operation: .runtimeDiscovery, request: request)
			return nil
		}
		let initialActivity: LauncherActivity =
			hasPendingMigration
			? .preparingGame(sessionID: request.id)
			: .launchingGame(sessionID: request.id, processIdentifier: nil)
		guard let lease = lifecycle.begin(initialActivity) else { return nil }
		lifecycle.setStatus(hasPendingMigration ? .preparingWine : .startingGame)
		log.info(
			.launch, "requested",
			Self.launchDiagnostics(
				sessionID: request.id,
				region: request.region,
				lane: request.lane,
				options: request.options,
				batterySaver: request.usesBatterySaver,
				graphicsDiagnosticsEnabled: graphicsDiagnosticsEnabled
			)
		)
		session = ActiveGameSession(
			id: request.id,
			lease: lease,
			region: request.region,
			lane: request.lane,
			spawnGate: WineProcessSpawnGate(),
			usesGameMode: request.options.usesGameMode
		)
		return LaunchContext(request: request, lease: lease, runtime: runtime)
	}

	private func presentLaunchFailure(
		_ error: any Error,
		operation: SupportOperation = .launch,
		request: LaunchRequest
	) {
		presentRuntimeFailure(
			error,
			id: request.id,
			operation: operation,
			region: request.region
		)
	}

	private func runLaunch(_ context: LaunchContext) async {
		let id = context.request.id
		do {
			guard try await stopUnstoppedPrefix(context) else { return }
			guard let prepared = try prepareRuntime(context) else { return }
			guard let launch = try await spawn(context, prepared: prepared) else { return }
			try await monitor(context, launch: launch)
		} catch is CancellationError {
			guard activeGameSessionID == id, !applicationTerminationRequested else { return }
			// Stop owns cleanup once the game process is known.
			if case .stoppingGame(let sessionID, .some) = lifecycle.activity, sessionID == id {
				return
			}
			await stopAfterCancelledLaunch(
				runtime: context.runtime,
				sessionID: id,
				processIdentifier: lifecycle.activity.gameProcessIdentifier,
				region: context.request.region
			)
		} catch GameRuntimeError.runtimeWindowTimeout {
			guard !applicationTerminationRequested else { return }
			await handleWindowTimeout(
				runtime: context.runtime,
				sessionID: id,
				region: context.request.region
			)
		} catch {
			guard activeGameSessionID == id, !applicationTerminationRequested else { return }
			let launchError: any Error
			if !context.runtime.isNativeARMLane, RosettaAvailability.isBadCPUType(error) {
				lifecycle.state.readiness.intelTranslation = .unavailable
				launchError = GameRuntimeError.intelTranslationUnavailable
			} else {
				launchError = error
			}
			await stopAndFinishGameSession(
				using: context.runtime,
				sessionID: id,
				processIdentifier: lifecycle.activity.gameProcessIdentifier,
				region: context.request.region,
				terminalFailure: GameSessionTerminalFailure(
					error: launchError,
					operation: .launch,
					blocksGameLaunch: true
				)
			)
		}
	}

	// Stops a prefix that a background refresh left running. Returns false when the launch ended.
	// A failure ends the session here: nothing was spawned, so there is nothing else to clean up.
	private func stopUnstoppedPrefix(_ context: LaunchContext) async throws -> Bool {
		let id = context.request.id
		let runtime = context.runtime
		let prefixDirectory = context.request.prefixDirectory
		do {
			// No spawn gate: stopping through the session's gate would seal it against this launch.
			try await unstoppedPrefixes.retryShutdown(of: prefixDirectory) {
				try await runtime.stop(prefixDirectory: prefixDirectory, spawnGate: nil)
			}
		} catch {
			// A cancelled launch ends like any other, whatever the shutdown did.
			try Task.checkCancellation()
			guard activeGameSessionID == id, !applicationTerminationRequested else { return false }
			rememberTerminalFailure(
				GameSessionTerminalFailure(
					error: error, operation: .launch, blocksGameLaunch: true),
				for: id
			)
			let hadFailure = finishGameSession(id)
			onGameSessionEnded(GameSessionEndOutcome(hadFailure: hadFailure))
			return false
		}
		try Task.checkCancellation()
		return activeGameSessionID == id
	}

	// Returns nil when the session no longer owns the launch.
	private func prepareRuntime(_ context: LaunchContext) throws -> PreparedLaunch? {
		let request = context.request
		try Task.checkCancellation()
		guard activeGameSessionID == request.id else { return nil }
		RuntimeLoaderIcon.apply(to: context.runtime, log: log, setIcon: applyLoaderIcon)
		let features = context.runtime.features
		let screen = GameScreenList.system().resolve(request.options.display)
		if request.options.display != nil, screen?.isFallback == true {
			log.info(.launch, "display-fallback", ["reason": "disconnected"])
		}
		let displayConfiguration = WineDisplayConfiguration.current(
			renderingMode: request.options.renderingMode,
			backingScaleFactor: screen?.screen.backingScaleFactor ?? 1,

			metalFXSupported: features.metalFXSpatialUpscaling
		)
		let environment = RuntimePatchEnvironment.environment(
			for: request.region,
			lane: request.lane,
			usesHardwareCursor: request.usesHardwareCursor,
			displayMode: request.options.displayMode,
			disabledPatches: request.disabledRuntimePatches,
			features: features
		)
		return PreparedLaunch(
			displayConfiguration: displayConfiguration,
			environment: environment,
			usesNativeFullscreenSpace: features.usesNativeFullscreenSpace(
				for: request.options.displayMode),
			screen: screen
		)
	}

	// Returns nil when the session no longer owns the launch.
	private func spawn(
		_ context: LaunchContext, prepared: PreparedLaunch
	) async throws
		-> WineLaunch?
	{
		let request = context.request
		guard let spawnGate = session?.spawnGate, activeGameSessionID == request.id else {
			return nil
		}
		let screen = prepared.screen
		// The notch sits outside a native Space's content area, so Unity gets the shorter height.
		let fullscreenDisplay =
			prepared.usesNativeFullscreenSpace
			? screen?.fullscreenDisplay.nativeSpaceContent
			: screen?.fullscreenDisplay
		let fittedWindowSize = request.options.launchWindowSize(on: screen?.metrics)
		if request.options.displayMode != .fullscreen,
			fittedWindowSize != request.options.windowSize
		{
			log.info(
				.launch, "window-scaled",
				[
					"requested": request.options.windowSize.storageValue,
					"fitted": fittedWindowSize.storageValue,
				]
			)
		}
		await SessionLogRotation.rotate(region: request.region, paths: paths, log: log)
		guard activeGameSessionID == request.id else { return nil }
		var gameArguments = ["-logFile", AppPaths.windowsUnityLogPath]
		if context.runtime.isNativeARMLane {
			// The ARM64EC Wine build cannot set up AppContainer for the SDK login view; its
			// browser process aborts and the game throws. Keep the flag on this lane only.
			gameArguments.append("--no-sandbox")
		}
		gameArguments += request.profile.startArguments
		gameArguments += request.options.playerArguments(
			gamePixelsPerPoint: prepared.displayConfiguration.gamePixelsPerPoint,
			fullscreenDisplay: fullscreenDisplay,
			screen: screen?.metrics,
			monitor: screen?.monitorArgument(
				fullscreen: request.options.displayMode == .fullscreen)
		)
		let launch = try await context.runtime.launch(
			gameExecutable: request.executable,
			prefixDirectory: request.prefixDirectory,
			gameArguments: gameArguments,
			displayConfiguration: prepared.displayConfiguration,
			graphicsDiagnostics: graphicsDiagnosticsEnabled,
			debugLogging: request.usesDebugLogging,
			metalPerformanceHUDEnabled: request.options.usesMetalPerformanceHUD,
			synchronizationMode: request.options.synchronizationMode,
			frameRateLimit: request.frameRateCap,
			runtimeEnvironmentOverrides: prepared.environment,
			profile: .profile(for: request.region),
			sessionID: request.id,
			server: request.region,
			gameIconURL: customGameIconURL(),
			logURL: paths.runtimeLogFile(for: request.region),
			log: log,
			spawnGate: spawnGate
		)
		log.info(
			.launch, "runtime-started",
			[
				"session": request.id,
				"pid": launch.processIdentifier,
				"elapsed": Self.launchDuration(since: request.requestedAt),
			]
		)
		guard activeGameSessionID == request.id, !applicationTerminationRequested else {
			return nil
		}
		if Task.isCancelled {
			await stopAfterCancelledLaunch(
				runtime: context.runtime,
				sessionID: request.id,
				processIdentifier: launch.processIdentifier,
				region: request.region
			)
			return nil
		}
		return launch
	}

	private func monitor(_ context: LaunchContext, launch: WineLaunch) async throws {
		let request = context.request
		updateSessionActivity(
			.launchingGame(sessionID: request.id, processIdentifier: launch.processIdentifier),
			lease: context.lease
		)
		lifecycle.setStatus(.startingGame)
		monitorGame(launch: launch, runtime: context.runtime, sessionID: request.id)
		if request.options.usesGameMode {
			requestGameMode(on: true, sessionID: request.id)
		}
		try await WineWindowReadiness.wait(processIdentifier: launch.processIdentifier)
		guard activeGameSessionID == request.id, isGameActive, !applicationTerminationRequested
		else { return }
		updateSessionActivity(
			.runningGame(sessionID: request.id, processIdentifier: launch.processIdentifier),
			lease: context.lease
		)
		lifecycle.setStatus(.running)
		gameRunningSince = .now
		playtimeStatistics.start(sessionID: request.id, region: request.region)
		monitorGamePrefix(using: context.runtime, sessionID: request.id)
		log.info(
			.launch, "window-visible",
			[
				"session": request.id,
				"elapsed": Self.launchDuration(since: request.requestedAt),
			]
		)
	}
}
