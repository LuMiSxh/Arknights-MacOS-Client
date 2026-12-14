// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

extension EndfieldSessionController {
	func monitorPrefix(sessionID: UUID) {
		guard let runtime = session?.runtime, let prefixDirectory = session?.prefixDirectory
		else { return }
		session?.monitorTask?.cancel()
		session?.monitorTask = Task { [weak self, log] in
			do {
				try await runtime.waitUntilStopped(prefixDirectory: prefixDirectory)
			} catch {
				guard !Task.isCancelled else { return }
				log.warning(.session, "endfield-monitor-failed", error: error)
			}
			guard !Task.isCancelled else { return }
			await self?.stopAndFinish(sessionID: sessionID)
		}
	}

	/// Single-flight per session: a second caller returns while a shutdown runs. The lease ends
	/// only after `runtime.stop` confirms prefix-wide shutdown. A failed stop keeps the session
	/// in `stoppingGame` so `stopGame()` can retry it.
	func stopAndFinish(sessionID: UUID, failure: (any Error)? = nil) async {
		guard let active = session, active.id == sessionID, !active.isStopInFlight else { return }
		session?.isStopInFlight = true
		if let failure { session?.pendingFailure = failure }
		active.spawnGate.denyFurtherSpawns()
		lifecycle.update(
			active.lease,
			to: .stoppingGame(
				sessionID: sessionID, processIdentifier: lifecycle.activity.gameProcessIdentifier))
		lifecycle.setStatus(.stoppingGame)
		let runtime = active.runtime
		let prefixDirectory = active.prefixDirectory
		let spawnGate = active.spawnGate
		do {
			// An unstructured task does not inherit cancellation, so the wineserver wait survives
			// the cancelled launch or monitor task that called this.
			try await Task {
				try await runtime.stop(prefixDirectory: prefixDirectory, spawnGate: spawnGate)
			}.value
		} catch {
			guard session?.id == sessionID else { return }
			session?.isStopInFlight = false
			log.error(.session, "endfield-prefix-stop-failed", error: error)
			lifecycle.show(error)
			return
		}
		guard session?.id == sessionID else { return }
		finish(sessionID: sessionID)
	}

	private func finish(sessionID: UUID) {
		guard let active = session, active.id == sessionID else { return }
		let failure = active.pendingFailure
		playtimeStatistics?.finish(sessionID: sessionID)
		if active.usesGameMode {
			requestGameMode(on: false, sessionID: nil)
		}
		active.cancelTasks()
		session = nil
		if lifecycle.end(active.lease) {
			lifecycle.setStatus(.ready)
		}
		if let failure {
			lifecycle.show(failure, blocksGameLaunch: true)
		}
	}

	package func stopGameForApplicationTermination() {
		defer { playtimeStatistics?.persistForTermination() }
		guard let active = session, !applicationTerminationRequested else { return }
		applicationTerminationRequested = true
		session?.isStopInFlight = true
		active.spawnGate.denyFurtherSpawns()
		active.cancelTasks()
		playtimeStatistics?.finish(sessionID: active.id)
		if active.usesGameMode {
			session?.usesGameMode = false
			GamePolicyControl.setGameModeBlocking(on: false, log: log)
		}
		active.runtime.stopSynchronously(prefixDirectory: active.prefixDirectory, log: log)
	}

	func requestGameMode(on: Bool, sessionID: UUID?) {
		gameModeChain.request(on: on, log: log) { [weak self] in
			guard let self else { return false }
			return session?.id == sessionID && !applicationTerminationRequested
		}
	}
}
