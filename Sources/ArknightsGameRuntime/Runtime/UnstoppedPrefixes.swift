// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

/// Remembers, in memory only, the environment folders whose Wine shutdown failed after a
/// background refresh. The next operation on such a folder stops it first.
@MainActor
package final class UnstoppedPrefixes {
	private var runtimes: [URL: any GameEnvironmentRefreshing] = [:]
	private let log: LauncherLog

	init(log: LauncherLog) {
		self.log = log
	}

	func remember(_ prefix: URL, runtime: any GameEnvironmentRefreshing, failure: any Error) {
		logFailure(failure, prefix: prefix)
		runtimes[prefix] = runtime
	}

	func contains(_ prefix: URL) -> Bool {
		runtimes[prefix] != nil
	}

	func forget(_ prefix: URL) {
		runtimes[prefix] = nil
	}

	/// Tries the shutdown of a remembered folder again and does nothing for any other folder. The
	/// shutdown completes also when the caller cancels. A folder whose runtime was removed is
	/// forgotten, because nothing can stop it from here.
	package func retryShutdown(of prefix: URL) async throws {
		guard let runtime = runtimes[prefix] else { return }
		guard runtime.canStop else {
			log.warning(
				.runtime, "environment-shutdown-unavailable",
				["environment": prefix.lastPathComponent])
			forget(prefix)
			return
		}
		do {
			// An unstructured task does not inherit cancellation, so `wineserver -k` and `-w` still run.
			// No spawn gate: stopping through a launch's gate would seal it against that launch.
			try await Task {
				try await runtime.stop(prefixDirectory: prefix, spawnGate: nil)
			}.value
		} catch {
			logFailure(error, prefix: prefix)
			throw error
		}
		forget(prefix)
	}

	/// Stops every remembered folder and `active` at the same time, each once, and returns when all
	/// of them are done.
	func stopAllSynchronously(
		including active: (runtime: any GameEnvironmentRefreshing, directory: URL)?
	) {
		var targets = runtimes
		if let active, targets[active.directory] == nil {
			targets[active.directory] = active.runtime
		}
		Self.stopConcurrently(targets, log: log)
	}

	// Nonisolated, so the dispatched closures do not inherit the main actor and trap off it.
	private nonisolated static func stopConcurrently(
		_ targets: [URL: any GameEnvironmentRefreshing], log: LauncherLog
	) {
		let group = DispatchGroup()
		// The blocked main thread waits for this work, so it runs at the main thread's priority.
		let queue = DispatchQueue.global(qos: .userInteractive)
		for (prefix, runtime) in targets {
			queue.async(group: group) {
				runtime.stopSynchronously(prefixDirectory: prefix, log: log)
			}
		}
		group.wait()
	}

	private func logFailure(_ error: any Error, prefix: URL) {
		log.error(
			.runtime, "environment-shutdown-failed",
			["environment": prefix.lastPathComponent], error: error)
	}
}
