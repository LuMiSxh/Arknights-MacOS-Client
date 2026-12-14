// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

/// The prefix, process, and window steps of one Endfield launch. `WineRuntime` is the production
/// conformance; tests substitute a fake that suspends where the real steps run Wine.
protocol EndfieldRuntimeDriving: WineRuntimeSessionControlling {
	var endfieldSupport: EndfieldRuntimeSupport? { get }

	func endfieldEnvironment(prefixDirectory: URL, debugLogging: Bool) -> [String: String]

	func prepareEndfieldPrefix(
		at prefixDirectory: URL,
		gameDirectory: URL,
		environment: [String: String],
		logHandle: FileHandle,
		logURL: URL,
		log: LauncherLog,
		spawnGate: WineProcessSpawnGate
	) async throws

	func applyEndfieldRegistry(
		_ entries: [WineRegistryEntry],
		prefixDirectory: URL,
		environment: [String: String],
		logHandle: FileHandle,
		log: LauncherLog,
		spawnGate: WineProcessSpawnGate
	) async throws

	/// Returns the process identifier. Throws `CancellationError` when the gate denies the spawn.
	func spawnEndfield(
		_ plan: EndfieldLaunchPlan,
		prefixDirectory: URL,
		logHandle: FileHandle,
		spawnGate: WineProcessSpawnGate
	) throws -> Int32

	func waitForEndfieldWindow(
		processIdentifier: Int32,
		clock: any Clock<Duration>
	) async throws

	/// Kills the prefix and blocks until wineserver exits; only for app termination.
	func stopSynchronously(prefixDirectory: URL, log: LauncherLog?)
}

extension WineRuntime: EndfieldRuntimeDriving {
	var endfieldSupport: EndfieldRuntimeSupport? { endfield }

	func endfieldEnvironment(prefixDirectory: URL, debugLogging: Bool) -> [String: String] {
		runtimeEnvironment(
			prefixDirectory: prefixDirectory,
			frameRateLimit: nil,
			synchronizationMode: .msync,
			debugLogging: debugLogging
		)
	}

	func prepareEndfieldPrefix(
		at prefixDirectory: URL,
		gameDirectory: URL,
		environment: [String: String],
		logHandle: FileHandle,
		logURL: URL,
		log: LauncherLog,
		spawnGate: WineProcessSpawnGate
	) async throws {
		try await preparePrefixIfNeeded(
			at: prefixDirectory,
			gameDirectory: gameDirectory,
			logsDirectory: logURL.deletingLastPathComponent(),
			environment: environment,
			logHandle: logHandle,
			logURL: logURL,
			log: log,
			spawnGate: spawnGate
		)
	}

	func applyEndfieldRegistry(
		_ entries: [WineRegistryEntry],
		prefixDirectory: URL,
		environment: [String: String],
		logHandle: FileHandle,
		log: LauncherLog,
		spawnGate: WineProcessSpawnGate
	) async throws {
		try await applyRegistryEntries(
			entries,
			description: "Endfield display and graphics configuration",
			prefixDirectory: prefixDirectory,
			environment: environment,
			logHandle: logHandle,
			spawnGate: spawnGate,
			log: log
		)
	}

	func spawnEndfield(
		_ plan: EndfieldLaunchPlan,
		prefixDirectory: URL,
		logHandle: FileHandle,
		spawnGate: WineProcessSpawnGate
	) throws -> Int32 {
		let child = Process()
		child.executableURL = plan.executableURL
		child.arguments = plan.arguments
		child.environment = plan.environment
		child.currentDirectoryURL = prefixDirectory
		child.standardOutput = logHandle
		child.standardError = logHandle
		try spawnGate.runIfAllowed(process: child) {
			try child.run()
		}
		return child.processIdentifier
	}

	func waitForEndfieldWindow(
		processIdentifier: Int32,
		clock: any Clock<Duration>
	) async throws {
		try await WineWindowReadiness.wait(processIdentifier: processIdentifier, clock: clock)
	}
}
