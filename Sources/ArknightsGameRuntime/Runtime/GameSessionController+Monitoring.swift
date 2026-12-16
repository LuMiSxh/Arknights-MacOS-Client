// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

extension GameSessionController {
	package func stopGame() {
		guard let sessionID = activeGameSessionID, canStopGame else { return }
		let processIdentifier = lifecycle.activity.gameProcessIdentifier
		let region = session?.region ?? installation.region
		guard let processIdentifier else {
			// Wine is still being prepared or spawned; the launch task owns cleanup so a game
			// process that spawns concurrently is still stopped afterwards.
			session?.spawnGate.denyFurtherSpawns()
			updateSessionActivity(.stoppingGame(sessionID: sessionID, processIdentifier: nil))
			lifecycle.setStatus(.stoppingGame)
			log.info(.session, "stop-requested", ["phase": "launch"])
			session?.launchTask?.cancel()
			return
		}
		let runtime: any WineRuntimeSessionControlling
		do {
			runtime = try runtimeSessionControllerProvider()
		} catch {
			presentRuntimeFailure(
				error,
				id: sessionID,
				operation: .runtimeStop,
				region: region
			)
			return
		}
		beginStopGame(
			using: runtime,
			sessionID: sessionID,
			processIdentifier: processIdentifier,
			region: region
		)
	}

	func retryFailedRuntimeStop(sessionID: UUID, region: GameRegion) {
		guard activeGameSessionID == sessionID,
			session?.region == region,
			session?.isRuntimeStopInFlight != true,
			lifecycle.activity.activeGameSessionID == sessionID
		else { return }
		let processIdentifier = lifecycle.activity.gameProcessIdentifier
		let runtime: any WineRuntimeSessionControlling
		do {
			runtime = try runtimeSessionControllerProvider()
		} catch {
			presentRuntimeFailure(
				error,
				id: sessionID,
				operation: .runtimeStop,
				region: region
			)
			return
		}
		beginStopGame(
			using: runtime,
			sessionID: sessionID,
			processIdentifier: processIdentifier,
			region: region
		)
	}

	private func beginStopGame(
		using runtime: any WineRuntimeSessionControlling,
		sessionID: UUID,
		processIdentifier: Int32?,
		region: GameRegion
	) {
		session?.spawnGate.denyFurtherSpawns()
		updateSessionActivity(
			.stoppingGame(
				sessionID: sessionID,
				processIdentifier: processIdentifier
			))
		lifecycle.setStatus(.stoppingGame)
		session?.launchTask?.cancel()
		session?.monitorTask?.cancel()
		session?.monitorTask = Task { [weak self] in
			guard let self else { return }
			log.info(.session, "stop-requested")
			guard activeGameSessionID == sessionID else { return }
			await stopAndFinishGameSession(
				using: runtime,
				sessionID: sessionID,
				processIdentifier: processIdentifier,
				region: region
			)
		}
	}

	package func stopGameForApplicationTermination() {
		// Quit does not wait for the asynchronous save, so write the final playtime on every exit.
		defer { playtimeStatistics.persistForTermination() }
		guard isGameActive, !applicationTerminationRequested else { return }
		prepareForApplicationTermination()
		if let activeGameSessionID {
			playtimeStatistics.finish(sessionID: activeGameSessionID)
		}
		disableActiveGameMode(blocking: true)
		let lane = session?.lane ?? currentRuntimeLane()
		let runtime: WineRuntime
		do {
			runtime = try Self.discoverRuntime(
				paths: paths, lane: lane, compatibilityManager: gameCompatibilityManager)
		} catch {
			log.error(.session, "termination-stop-failed", error: error)
			return
		}
		runtime.stopSynchronously(
			prefixDirectory: paths.winePrefix(
				for: session?.region ?? installation.region, lane: lane),
			log: log
		)
	}

	func prepareForApplicationTermination() {
		applicationTerminationRequested = true
		session?.spawnGate.denyFurtherSpawns()
		session?.cancelTasks()
		if let sessionID = activeGameSessionID {
			updateSessionActivity(
				.stoppingGame(
					sessionID: sessionID,
					processIdentifier: lifecycle.activity.gameProcessIdentifier
				))
			lifecycle.setStatus(.stoppingGame)
		}
	}

	func monitorGame(
		launch: WineLaunch,
		runtime: any WineRuntimeSessionControlling,
		sessionID: UUID
	) {
		session?.monitorTask?.cancel()
		session?.processMonitorTask?.cancel()
		let logURL = paths.runtimeLogFile(for: session?.region ?? installation.region)
		session?.processMonitorTask = Task { [weak self, log, logURL] in
			let exit = await launch.waitUntilExit()
			guard let self, !Task.isCancelled else { return }
			let region = session?.region ?? installation.region
			switch Self.directWineProcessExitAction(
				activity: lifecycle.activity,
				sessionID: sessionID
			) {
			case .ignore:
				return
			case .startupFailure:
				markGameSessionStopping(sessionID, processIdentifier: launch.processIdentifier)
				session?.launchTask?.cancel()
				let since = gameRunningSince
				let diagnostics = await Self.collectExitDiagnostics(
					exit,
					since: since,
					logURL: logURL,
					log: log
				)
				guard activeGameSessionID == sessionID else { return }
				log.error(.session, "process-exited", diagnostics)
				await stopAndFinishGameSession(
					using: runtime,
					sessionID: sessionID,
					processIdentifier: launch.processIdentifier,
					region: region,
					terminalFailure: GameSessionTerminalFailure(
						error: GameRuntimeError.runtimeExited(status: exit.status, log: logURL),
						operation: .runtimeExit,
						blocksGameLaunch: true
					)
				)
			case .gameExited:
				markGameSessionStopping(sessionID, processIdentifier: launch.processIdentifier)
				let since = gameRunningSince
				gameRunningSince = nil
				let diagnostics = await Self.collectExitDiagnostics(
					exit,
					since: since,
					logURL: exit.status == 0 && exit.reason == .exit ? nil : logURL,
					log: log
				)
				guard activeGameSessionID == sessionID else { return }
				if exit.status == 0, exit.reason == .exit {
					log.info(.session, "process-exited", diagnostics)
				} else {
					log.error(.session, "process-exited", diagnostics)
				}
				guard activeGameSessionID == sessionID else { return }
				let failure =
					exit.status == 0 && exit.reason == .exit
					? nil
					: GameSessionTerminalFailure(
						error: GameRuntimeError.runtimeExited(status: exit.status, log: logURL),
						operation: .runtimeExit,
						blocksGameLaunch: false
					)
				await stopAndFinishGameSession(
					using: runtime,
					sessionID: sessionID,
					processIdentifier: launch.processIdentifier,
					region: region,
					terminalFailure: failure
				)
			}
		}
	}

	func monitorGamePrefix(
		using runtime: any WineRuntimeSessionControlling,
		sessionID: UUID
	) {
		session?.monitorTask?.cancel()
		let region = session?.region ?? installation.region
		let lane = session?.lane ?? currentRuntimeLane()
		let prefixDirectory = paths.winePrefix(for: region, lane: lane)
		session?.monitorTask = Task { [weak self, log, prefixDirectory, region, lane] in
			do {
				try await runtime.waitUntilStopped(prefixDirectory: prefixDirectory)
			} catch {
				guard !Task.isCancelled else { return }
				log.error(.session, "monitor-failed", error: error)
				guard let self, !Task.isCancelled, activeGameSessionID == sessionID else {
					return
				}
				await stopAndFinishGameSession(
					using: runtime,
					sessionID: sessionID,
					processIdentifier: lifecycle.activity.gameProcessIdentifier,
					region: region
				)
				return
			}
			guard let self, !Task.isCancelled, activeGameSessionID == sessionID else { return }
			if let processMonitorTask = session?.processMonitorTask {
				await processMonitorTask.value
			}
			guard !Task.isCancelled, activeGameSessionID == sessionID else { return }
			let hadFailure = finishGameSession(sessionID)
			await SDKLogCollector.collect(
				publisher: region.publisher, paths: paths, lane: lane, log: log)
			await gameModeChain?.value
			onGameSessionEnded(GameSessionEndOutcome(sessionID: sessionID, hadFailure: hadFailure))
		}
	}

	func stopAndFinishGameSession(
		using runtime: any WineRuntimeSessionControlling,
		sessionID: UUID,
		processIdentifier: Int32?,
		region: GameRegion,
		terminalFailure: GameSessionTerminalFailure? = nil
	) async {
		guard activeGameSessionID == sessionID else { return }
		guard session?.isRuntimeStopInFlight != true else { return }
		session?.isRuntimeStopInFlight = true
		defer {
			if session?.id == sessionID {
				session?.isRuntimeStopInFlight = false
			}
		}
		let spawnGate = session?.spawnGate
		spawnGate?.denyFurtherSpawns()
		rememberTerminalFailure(terminalFailure, for: sessionID)
		markGameSessionStopping(sessionID, processIdentifier: processIdentifier)
		let lane = session?.lane ?? currentRuntimeLane()
		do {
			let prefixDirectory = paths.winePrefix(for: region, lane: lane)
			// Cancelling the owning task must not skip prefix shutdown; the wineserver wait runs inside stop.
			// An unstructured task does not inherit cancellation, and `withTaskCancellationShield` needs macOS 27.
			try await Task {
				try await runtime.stop(prefixDirectory: prefixDirectory, spawnGate: spawnGate)
			}.value
		} catch {
			guard activeGameSessionID == sessionID else { return }
			log.error(.session, "cleanup-failed", error: error)
			presentRuntimeFailure(
				error,
				id: sessionID,
				operation: .runtimeStop,
				region: region
			)
			return
		}
		guard activeGameSessionID == sessionID else { return }
		let hadFailure = finishGameSession(sessionID)
		await SDKLogCollector.collect(
			publisher: region.publisher, paths: paths, lane: lane, log: log)
		await gameModeChain?.value
		onGameSessionEnded(GameSessionEndOutcome(sessionID: sessionID, hadFailure: hadFailure))
	}

	@discardableResult
	func finishGameSession(_ sessionID: UUID) -> Bool {
		guard activeGameSessionID == sessionID else { return false }
		let terminalFailure = takeTerminalFailure(for: sessionID)
		let sessionRegion = session?.region ?? installation.region
		playtimeStatistics.finish(sessionID: sessionID)
		if let lease = session?.lease {
			lifecycle.end(lease)
		}
		disableActiveGameMode()
		session?.cancelTasks()
		session = nil
		lifecycle.setStatus(installation.isGameUpdateAvailable ? .updateAvailable : .ready)
		if let terminalFailure {
			presentRuntimeFailure(
				terminalFailure.error,
				id: sessionID,
				operation: terminalFailure.operation,
				region: sessionRegion,
				blocksGameLaunch: terminalFailure.blocksGameLaunch
			)
		}
		log.debug(.session, "stopped")
		return terminalFailure != nil
	}

	private func markGameSessionStopping(_ sessionID: UUID, processIdentifier: Int32?) {
		guard activeGameSessionID == sessionID else { return }
		updateSessionActivity(
			.stoppingGame(
				sessionID: sessionID,
				processIdentifier: processIdentifier ?? lifecycle.activity.gameProcessIdentifier
			))
		lifecycle.setStatus(.stoppingGame)
	}

	func updateSessionActivity(_ activity: LauncherActivity, lease: ActivityLease? = nil) {
		guard let lease = lease ?? session?.lease else { return }
		lifecycle.update(lease, to: activity)
	}

	func disableActiveGameMode(blocking: Bool = false) {
		guard session?.usesGameMode == true else { return }
		session?.usesGameMode = false
		if blocking {
			GamePolicyControl.setGameModeBlocking(on: false, log: log)
		} else {
			requestGameMode(on: false, sessionID: nil)
		}
	}

	/// Queues a Game Mode change behind the previous one. An `on` request is dropped when its
	/// session ended or the app is quitting by the time it reaches the front.
	func requestGameMode(on: Bool, sessionID: UUID?) {
		let previous = gameModeChain
		gameModeChain = Task { [weak self, log] in
			await previous?.value
			if on {
				guard let self, activeGameSessionID == sessionID, !applicationTerminationRequested
				else { return }
			}
			await GamePolicyControl.setGameMode(on: on, log: log)
		}
	}
}
