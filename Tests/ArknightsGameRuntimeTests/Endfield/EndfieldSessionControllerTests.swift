// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsTestSupport
import Foundation
import Synchronization
import Testing

@testable import ArknightsGameRuntime

private struct StopFailure: Error {}

/// Stands in for Wine. `prepare` and `stop` suspend until the test releases them.
private final class FakeEndfieldRuntime: EndfieldRuntimeDriving {
	private struct Counts {
		var stops = 0
		var spawns = 0
		var failingStops = 0
	}

	private let counts = Mutex(Counts())
	private let prepareEntered: AsyncStream<Void>.Continuation
	let prepareEnteredStream: AsyncStream<Void>
	private let prepareRelease: AsyncStream<Void>.Continuation
	private let prepareReleaseStream: AsyncStream<Void>
	private let stopRelease: AsyncStream<Void>.Continuation
	private let stopReleaseStream: AsyncStream<Void>
	// Never yields; holding the continuation keeps the stream open until the task is cancelled.
	private let neverStopped: AsyncStream<Void>.Continuation
	private let neverStoppedStream: AsyncStream<Void>

	init(failingStops: Int = 0) {
		(prepareEnteredStream, prepareEntered) = AsyncStream.makeStream(
			bufferingPolicy: .bufferingNewest(1))
		(prepareReleaseStream, prepareRelease) = AsyncStream.makeStream(
			bufferingPolicy: .bufferingNewest(1))
		(stopReleaseStream, stopRelease) = AsyncStream.makeStream(
			bufferingPolicy: .bufferingNewest(8))
		(neverStoppedStream, neverStopped) = AsyncStream.makeStream(
			bufferingPolicy: .bufferingNewest(1))
		counts.withLock { $0.failingStops = failingStops }
	}

	var stopCount: Int { counts.withLock { $0.stops } }
	var spawnCount: Int { counts.withLock { $0.spawns } }
	func releasePrepare() { prepareRelease.yield() }
	func releaseStop() { stopRelease.yield() }

	var endfieldSupport: EndfieldRuntimeSupport? {
		EndfieldRuntimeSupport(
			executableURL: URL(filePath: "/Runtime/bin/Endfield"),
			loaderBundleURL: URL(filePath: "/Runtime/Endfield.app"),
			stepministratorURL: URL(filePath: "/Runtime/stepministrator.exe"),
			vulkanICDURL: URL(filePath: "/Runtime/icd.json"))
	}

	func endfieldEnvironment(prefixDirectory: URL, debugLogging: Bool) -> [String: String] { [:] }

	func prepareEndfieldPrefix(
		at prefixDirectory: URL, gameDirectory: URL, environment: [String: String],
		logHandle: FileHandle, logURL: URL, log: LauncherLog, spawnGate: WineProcessSpawnGate
	) async throws {
		prepareEntered.yield()
		for await _ in prepareReleaseStream { break }
		try Task.checkCancellation()
	}

	func applyEndfieldRegistry(
		_ entries: [WineRegistryEntry], prefixDirectory: URL, environment: [String: String],
		logHandle: FileHandle, log: LauncherLog, spawnGate: WineProcessSpawnGate
	) async throws {}

	func spawnEndfield(
		_ plan: EndfieldLaunchPlan, prefixDirectory: URL, logHandle: FileHandle,
		spawnGate: WineProcessSpawnGate
	) throws -> Int32 {
		counts.withLock { $0.spawns += 1 }
		return 4242
	}

	func waitForEndfieldWindow(processIdentifier: Int32, clock: any Clock<Duration>) async throws {
		try await clock.sleep(for: .seconds(3600))
	}

	func stopSynchronously(prefixDirectory: URL, log: LauncherLog?) {}

	func waitUntilStopped(prefixDirectory: URL) async throws {
		for await _ in neverStoppedStream {}
		try Task.checkCancellation()
	}

	func stop(prefixDirectory: URL, spawnGate: WineProcessSpawnGate?) async throws {
		counts.withLock { $0.stops += 1 }
		for await _ in stopReleaseStream { break }
		let fails = counts.withLock { counts -> Bool in
			defer { counts.failingStops = max(0, counts.failingStops - 1) }
			return counts.failingStops > 0
		}
		if fails { throw StopFailure() }
	}
}

@MainActor
private struct Harness {
	let storage: TemporaryDirectory
	let lifecycle: LauncherLifecycleStore
	let runtime: FakeEndfieldRuntime
	let controller: EndfieldSessionController

	init(failingStops: Int = 0) throws {
		storage = try TemporaryDirectory("EndfieldSessionControllerTests")
		let paths = AppPaths(applicationSupportDirectory: storage.url)
		let game = storage.url.appending(path: "Game", directoryHint: .isDirectory)
		try FileManager.default.createDirectory(at: game, withIntermediateDirectories: true)
		FileManager.default.createFile(
			atPath: game.appending(path: AppConstants.Endfield.executableName).path,
			contents: Data())
		lifecycle = makeLifecycleStore(in: storage)
		runtime = FakeEndfieldRuntime(failingStops: failingStops)
		let settings = LauncherPreferencesController(
			store: LauncherPreferencesStore(
				defaults: makeIsolatedDefaults().defaults, themeCacheURL: makeUnusedThemeCacheURL())
		)
		let fake = runtime
		controller = EndfieldSessionController(
			lifecycle: lifecycle,
			settings: settings,
			paths: paths,
			log: LauncherLog(fileURL: paths.launcherLogFile),
			clock: ContinuousClock(),
			runtimeProvider: { fake },
			installDirectoryProvider: { game }
		)
	}

	func launchUntilPreparing() async {
		controller.launch()
		for await _ in runtime.prepareEnteredStream { break }
	}

	func settle(until done: () -> Bool) async {
		while !done() { await Task.yield() }
	}
}

@MainActor
@Suite("Endfield session controller")
struct EndfieldSessionControllerTests {
	@Test
	func stoppingDuringLaunchRunsOnePrefixShutdownAndEndsTheLeaseOnce() async throws {
		let harness = try Harness()
		defer { harness.storage.remove() }
		await harness.launchUntilPreparing()

		harness.controller.stopGame()
		for _ in 0..<50 { await Task.yield() }
		harness.runtime.releaseStop()
		harness.runtime.releaseStop()
		await harness.settle { !harness.controller.isGameActive }

		#expect(harness.runtime.stopCount == 1)
		#expect(harness.runtime.spawnCount == 0)
		#expect(harness.lifecycle.activity == .idle)
	}

	@Test
	func aFailedShutdownKeepsThePrefixOwnedUntilARetrySucceeds() async throws {
		let harness = try Harness(failingStops: 1)
		defer { harness.storage.remove() }
		await harness.launchUntilPreparing()

		harness.controller.stopGame()
		harness.runtime.releaseStop()
		await harness.settle { harness.lifecycle.state.presentation.failure != nil }

		#expect(harness.controller.isGameActive)
		#expect(harness.lifecycle.activity.isGameActive)
		#expect(harness.lifecycle.activity != .idle)

		harness.controller.stopGame()
		harness.runtime.releaseStop()
		await harness.settle { !harness.controller.isGameActive }

		#expect(harness.runtime.stopCount == 2)
		#expect(harness.lifecycle.activity == .idle)
	}

	@Test
	func aLaunchThatLostItsLeaseDuringPreparationDoesNotSpawn() async throws {
		let harness = try Harness()
		defer { harness.storage.remove() }
		await harness.launchUntilPreparing()

		harness.lifecycle.simulateActivity(.idle)
		harness.runtime.releasePrepare()
		harness.runtime.releaseStop()
		await harness.settle { !harness.controller.isGameActive }

		#expect(harness.runtime.spawnCount == 0)
		#expect(harness.runtime.stopCount == 1)
		#expect(harness.lifecycle.activity == .idle)
	}
}
