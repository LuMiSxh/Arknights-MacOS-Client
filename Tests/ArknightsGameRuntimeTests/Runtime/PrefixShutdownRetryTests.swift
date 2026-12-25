// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsRuntimeTestSupport
import ArknightsTestSupport
import Foundation
import Synchronization
import Testing

@testable import ArknightsGameInstallation
@testable import ArknightsGameRuntime

/// A refresh whose migration succeeds and whose prefix-wide shutdown does not.
private final class UnstoppableRefresher: GameEnvironmentRefreshing {
	private let events = Mutex<[String]>([])
	private let stops: Bool
	let canStop: Bool

	init(laterStopsSucceed: Bool, canStop: Bool = true) {
		stops = laterStopsSucceed
		self.canStop = canStop
	}

	var recorded: [String] { events.withLock { $0 } }

	func refreshPrefixIfPending(
		at prefixDirectory: URL,
		gameDirectory: URL,
		logURL: URL,
		log: LauncherLog?,
		spawnGate: WineProcessSpawnGate
	) async throws -> Bool {
		events.withLock { $0.append("refresh") }
		throw PrefixShutdownFailure(
			shutdown: GameRuntimeError.runtimeConfiguration("still running"), migration: nil)
	}

	func stop(prefixDirectory: URL, spawnGate: WineProcessSpawnGate?) async throws {
		events.withLock { $0.append("stop") }
		if !stops { throw GameRuntimeError.runtimeConfiguration("still running") }
	}

	func stopSynchronously(prefixDirectory: URL, log: LauncherLog?) {
		events.withLock { $0.append("stopSynchronously \(prefixDirectory.lastPathComponent)") }
	}
}

/// Each shutdown returns only after all expected shutdowns have started, and records its folder
/// only then. Shutdowns that run one after the other time out instead.
private final class RendezvousStopper: GameEnvironmentRefreshing, @unchecked Sendable {
	// `condition` guards `arrived` and `met`.
	private let condition = NSCondition()
	private let expected: Int
	private var arrived = 0
	private var met: [String] = []
	let canStop = true

	init(expected: Int) {
		self.expected = expected
	}

	var metShutdowns: [String] { condition.withLock { met.sorted() } }

	func refreshPrefixIfPending(
		at prefixDirectory: URL,
		gameDirectory: URL,
		logURL: URL,
		log: LauncherLog?,
		spawnGate: WineProcessSpawnGate
	) async throws -> Bool { false }

	func stop(prefixDirectory: URL, spawnGate: WineProcessSpawnGate?) async throws {}

	func stopSynchronously(prefixDirectory: URL, log: LauncherLog?) {
		condition.withLock {
			arrived += 1
			condition.broadcast()
			let deadline = Date(timeIntervalSinceNow: 5)
			while arrived < expected {
				guard condition.wait(until: deadline) else { return }
			}
			met.append(prefixDirectory.lastPathComponent)
		}
	}
}

@MainActor
private final class UnusedPlaytime: PlaytimeRecording {
	func start(sessionID: UUID, region: GameRegion) {}
	func finish(sessionID: UUID) -> TimeInterval? { nil }
	func persistForTermination() {}
}

/// An installed x86 runtime whose tools are shell scripts. `wineserver` records its arguments,
/// and the game loader always fails, so a launch ends right after it first uses the runtime.
@MainActor
private struct LaunchFixture {
	let storage: TemporaryDirectory
	let paths: AppPaths
	let lifecycle: LauncherLifecycleStore
	let session: GameSessionController
	let refresh: GameEnvironmentRefreshController
	let prefix: URL

	/// A nil `refresher` refreshes with the installed script runtime.
	init(refresher: UnstoppableRefresher?, shutdownWorks: Bool) throws {
		storage = try TemporaryDirectory("PrefixShutdownRetryTests")
		let root = storage.url
		let paths = AppPaths(
			applicationSupportDirectory: root, cachesDirectory: root,
			libraryDirectory: root, downloadsDirectory: root,
			runtimeSelection: RuntimeSelection(override: .x86))
		self.paths = paths
		prefix = paths.winePrefix(for: .yostar, lane: .x86)
		try FileManager.default.createDirectory(at: prefix, withIntermediateDirectories: true)
		try Data().write(to: prefix.appending(path: "system.reg"))
		let version = "1.0.0"
		try Self.installRuntime(
			version: version, paths: paths, root: root, shutdownWorks: shutdownWorks)

		lifecycle = makeLifecycleStore(in: storage)
		lifecycle.state.readiness.intelTranslation = .available
		let log = LauncherLog(fileURL: root.appending(path: "session.log"))
		let defaults = makeIsolatedDefaults("PrefixShutdownRetryTests").defaults
		let preferences = LauncherPreferencesStore(
			defaults: defaults, themeCacheURL: makeUnusedThemeCacheURL())
		let installation = InstallationController(
			lifecycle: lifecycle,
			installer: GameInstaller(
				api: LauncherAPI(), compatibilityManager: GameCompatibilityManager()),
			paths: paths,
			preferences: preferences, log: log, region: .global)
		try FileManager.default.createDirectory(
			at: installation.installDirectory, withIntermediateDirectories: true)
		try Data().write(to: installation.installDirectory.appending(path: "Arknights.exe"))
		session = GameSessionController(
			lifecycle: lifecycle,
			installation: installation,
			settings: LauncherPreferencesController(store: preferences),
			intelTranslation: IntelTranslationController(
				lifecycle: lifecycle, runtimeLane: { .x86 }),
			paths: paths,
			log: log,
			gameCompatibilityManager: GameCompatibilityManager(),
			playtimeStatistics: UnusedPlaytime(),
			graphicsDiagnosticsEnabled: false
		)
		let configuration = try makeRuntimeConfiguration(x86: makeRuntimeLane(version: version))
		let compatibility = GameCompatibilityManager()
		session.runtimeConfiguration = { configuration }
		let gameDirectory = installation.installDirectory
		refresh = GameEnvironmentRefreshController(
			lifecycle: lifecycle,
			paths: paths,
			lane: { .x86 },
			installedRegions: { [.global] },
			gameDirectory: { _ in gameDirectory },
			isLaunchPendingOrActive: { false },
			unstoppedPrefixes: session.unstoppedPrefixes,
			log: log,
			runtime: { _ in
				if let refresher { return refresher }
				return try GameSessionController.discoverRuntime(
					paths: paths, lane: .x86, configuration: configuration,
					compatibilityManager: compatibility)
			}
		)
	}

	var wineserverCalls: [String] {
		get throws {
			let url = storage.url.appending(path: "wineserver.calls")
			guard FileManager.default.fileExists(atPath: url.path) else { return [] }
			return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(
				String.init)
		}
	}

	func refreshOnce() async {
		refresh.requestRefresh()
		await waitForCondition { lifecycle.activity == .idle }
	}

	private static func installRuntime(
		version: String, paths: AppPaths, root: URL, shutdownWorks: Bool
	) throws {
		try makeInstalledRuntime(version: version, lane: .x86, paths: paths)
		let directory = paths.runtimeVersionDirectory(for: .x86, version: version)
		var manifest = makeRuntimeLane(version: version)
		manifest["architecture"] = "x86"
		try JSONSerialization.data(withJSONObject: manifest).write(
			to: directory.appending(path: "RUNTIME.json"))
		let calls = root.appending(path: "wineserver.calls").path
		let waitStatus = shutdownWorks ? 0 : 3
		let scripts = [
			"Arknights": "exit 1",
			"wineserver": """
			echo "$1" >> '\(calls)'
			[ "$1" = "-w" ] && exit \(waitStatus)
			exit 0
			""",
		]
		let bin = directory.appending(path: "bin", directoryHint: .isDirectory)
		try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
		for (name, body) in scripts {
			let url = bin.appending(path: name)
			try Data("#!/bin/sh\n\(body)\n".utf8).write(to: url)
			try FileManager.default.setAttributes(
				[.posixPermissions: 0o755], ofItemAtPath: url.path)
		}
	}
}

@MainActor
struct PrefixShutdownRetryTests {
	/// The failed launch stops its own session with `-k`, `-k`, `-w`.
	@Test(
		.timeLimit(.minutes(1)),
		arguments: [
			(true, ["refresh", "stop"]),
			(false, []),
		])
	func theNextLaunchStopsOnlyAPrefixWhoseShutdownFailed(
		shutdownFailed: Bool, expected: [String]
	) async throws {
		let refresher = UnstoppableRefresher(laterStopsSucceed: true)
		let fixture = try LaunchFixture(refresher: refresher, shutdownWorks: true)
		defer { fixture.storage.remove() }
		if shutdownFailed { await fixture.refreshOnce() }

		fixture.session.launch()
		await waitForCondition {
			fixture.lifecycle.state.presentation.failure != nil
				&& fixture.lifecycle.activity == .idle
		}

		#expect(refresher.recorded == expected)
		#expect(try fixture.wineserverCalls == ["-k", "-k", "-w"])
		#expect(!fixture.session.unstoppedPrefixes.contains(fixture.prefix))
	}

	@Test(.timeLimit(.minutes(1)))
	func aFailingRetryEndsTheLaunchWithTheShutdownError() async throws {
		let refresher = UnstoppableRefresher(laterStopsSucceed: false)
		let fixture = try LaunchFixture(refresher: refresher, shutdownWorks: true)
		defer { fixture.storage.remove() }
		await fixture.refreshOnce()

		fixture.session.launch()
		await waitForCondition { fixture.lifecycle.state.presentation.failure != nil }

		#expect(refresher.recorded == ["refresh", "stop"])
		#expect(try fixture.wineserverCalls == [])
		#expect(fixture.lifecycle.activity == .idle)
		#expect(fixture.lifecycle.state.presentation.failure?.code == .runtimeSetupFailed)
		#expect(fixture.session.unstoppedPrefixes.contains(fixture.prefix))
	}

	@Test(.timeLimit(.minutes(1)))
	func aFailedShutdownIsRememberedEvenWhenTheMigrationFailedToo() async throws {
		let fixture = try LaunchFixture(refresher: nil, shutdownWorks: false)
		defer { fixture.storage.remove() }

		await fixture.refreshOnce()

		#expect(fixture.session.unstoppedPrefixes.contains(fixture.prefix))
	}

	@Test(
		.timeLimit(.minutes(1)),
		arguments: [
			(true, ["refresh", "stop", "refresh"]),
			(false, ["refresh", "stop"]),
		])
	func theNextRefreshStopsAnUnstoppedPrefixBeforeItUsesIt(
		stopsAgain: Bool, expected: [String]
	) async throws {
		let refresher = UnstoppableRefresher(laterStopsSucceed: stopsAgain)
		let fixture = try LaunchFixture(refresher: refresher, shutdownWorks: true)
		defer { fixture.storage.remove() }

		await fixture.refreshOnce()
		await fixture.refreshOnce()

		#expect(refresher.recorded == expected)
		#expect(fixture.session.unstoppedPrefixes.contains(fixture.prefix))
	}

	@Test(.timeLimit(.minutes(1)))
	func quittingStopsAnUnstoppedPrefix() async throws {
		let refresher = UnstoppableRefresher(laterStopsSucceed: true)
		let fixture = try LaunchFixture(refresher: refresher, shutdownWorks: true)
		defer { fixture.storage.remove() }
		await fixture.refreshOnce()

		fixture.refresh.cancelForApplicationTermination()

		#expect(
			refresher.recorded == [
				"refresh", "stopSynchronously \(fixture.prefix.lastPathComponent)",
			])
	}

	/// The active prefix is stopped once, also when an earlier shutdown of it failed.
	@Test(
		.timeLimit(.minutes(1)),
		arguments: [
			("c", ["a", "b", "c"]),
			("b", ["a", "b"]),
		])
	func quittingStopsAllPrefixesAtTheSameTime(active: String, expected: [String]) throws {
		let storage = try TemporaryDirectory("PrefixShutdownRetryTests")
		defer { storage.remove() }
		let unstopped = UnstoppedPrefixes(
			log: LauncherLog(fileURL: storage.url.appending(path: "session.log")))
		let stopper = RendezvousStopper(expected: expected.count)
		for name in ["a", "b"] {
			unstopped.remember(
				storage.url.appending(path: name), runtime: stopper,
				failure: GameRuntimeError.runtimeConfiguration("still running"))
		}

		unstopped.stopAllSynchronously(
			including: (stopper, storage.url.appending(path: active)))

		#expect(stopper.metShutdowns == expected)
	}

	@Test(
		.timeLimit(.minutes(1)),
		arguments: [
			(true, true, ["refresh", "stop"], false),
			(false, true, ["refresh", "stop"], true),
			// The remembered runtime was removed, so deletion no longer waits for a shutdown.
			(false, false, ["refresh"], false),
		])
	func deletingAnUnstoppedPrefixStopsItFirst(
		stopsAgain: Bool, runtimeRemains: Bool, expected: [String], folderRemains: Bool
	) async throws {
		let refresher = UnstoppableRefresher(
			laterStopsSucceed: stopsAgain, canStop: runtimeRemains)
		let fixture = try LaunchFixture(refresher: refresher, shutdownWorks: true)
		defer { fixture.storage.remove() }
		await fixture.refreshOnce()

		fixture.session.deleteWinePrefix()
		await waitForCondition { fixture.lifecycle.activity == .idle }

		#expect(refresher.recorded == expected)
		#expect(FileManager.default.fileExists(atPath: fixture.prefix.path) == folderRemains)
	}
}
