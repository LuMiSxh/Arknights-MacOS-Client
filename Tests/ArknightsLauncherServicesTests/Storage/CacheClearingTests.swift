// SPDX-License-Identifier: MPL-2.0

import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsCore
@testable import ArknightsLauncherServices

/// Fails every shutdown until `works` is set.
@MainActor
private final class PrefixShutdown {
	struct StillRunning: Error {}

	var works = false

	func stop(_ prefix: URL) throws {
		if !works { throw StillRunning() }
	}
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func clearingCachesLeavesAPrefixAloneUntilItsShutdownSucceeds() async throws {
	let temporary = try TemporaryDirectory("CacheClearingTests")
	defer { temporary.remove() }
	let root = temporary.url
	let log = LauncherLog(fileURL: root.appending(path: "launcher.log"))
	let lifecycle = LauncherLifecycleStore(log: log)
	let paths = AppPaths(
		applicationSupportDirectory: root.appending(path: "Support"),
		cachesDirectory: root.appending(path: "Caches"),
		libraryDirectory: root.appending(path: "Library")
	)
	let cache = paths.winePrefix(for: .global, lane: .x86).appending(
		path: "drive_c/users/crossover/AppData/Local/cache", directoryHint: .isDirectory)
	try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
	let shutdown = PrefixShutdown()
	let storage = StorageMaintenanceController(
		lifecycle: lifecycle,
		paths: paths,
		clearGalleryCache: {},
		stopUnstoppedPrefix: { try shutdown.stop($0) },
		log: log
	)

	storage.clearGameCache()
	await waitForCondition { lifecycle.activity == .idle }

	#expect(FileManager.default.fileExists(atPath: cache.path))
	let failure = try #require(lifecycle.state.presentation.failure)
	#expect(failure.code == .runtimeSetupFailed)

	shutdown.works = true
	#expect(storage.retryCacheFailure(id: failure.id))
	await waitForCondition { lifecycle.activity == .idle }

	#expect(!FileManager.default.fileExists(atPath: cache.path))
	#expect(lifecycle.state.presentation.failure == nil)
}
