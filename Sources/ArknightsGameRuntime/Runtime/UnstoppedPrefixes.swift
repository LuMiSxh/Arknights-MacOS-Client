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
	/// shutdown completes also when the caller cancels.
	func retryShutdown(
		of prefix: URL,
		stop: @escaping @Sendable () async throws -> Void
	) async throws {
		guard contains(prefix) else { return }
		do {
			// An unstructured task does not inherit cancellation, so `wineserver -k` and `-w` still run.
			try await Task { try await stop() }.value
		} catch {
			logFailure(error, prefix: prefix)
			throw error
		}
		forget(prefix)
	}

	func stopAllSynchronously() {
		for (prefix, runtime) in runtimes {
			runtime.stopSynchronously(prefixDirectory: prefix, log: log)
		}
	}

	private func logFailure(_ error: any Error, prefix: URL) {
		log.error(
			.runtime, "environment-shutdown-failed",
			["environment": prefix.lastPathComponent], error: error)
	}
}
