// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameInstallation
import Foundation

extension EndfieldSessionController {
	struct LaunchRequest {
		let sessionID: UUID
		let support: EndfieldRuntimeSupport
		let server: EndfieldServer
		let gameDirectory: URL
		let prefixDirectory: URL
		let disabledPatches: Set<RuntimePatch>
		let retinaMode: Bool
		let usesStepministrator: Bool
		let launchesThroughOfficialStarter: Bool
		let usesHUD: Bool
		let usesGameMode: Bool
		let debugLogging: Bool
	}

	// A launch that lost its session or lease, or was cancelled, throws `CancellationError`.
	// Stop owns cleanup in that case.
	private func requireLaunchOwnership(_ sessionID: UUID) throws {
		try Task.checkCancellation()
		guard session?.id == sessionID, lifecycle.activity.activeGameSessionID == sessionID
		else { throw CancellationError() }
	}

	func runLaunch(
		_ request: LaunchRequest,
		runtime: any EndfieldRuntimeDriving,
		spawnGate: WineProcessSpawnGate
	) async {
		let sessionID = request.sessionID
		do {
			try await launchGame(request, runtime: runtime, spawnGate: spawnGate)
		} catch is CancellationError {
			await stopAndFinish(sessionID: sessionID)
		} catch {
			await stopAndFinish(sessionID: sessionID, failure: error)
		}
	}

	private func launchGame(
		_ request: LaunchRequest,
		runtime: any EndfieldRuntimeDriving,
		spawnGate: WineProcessSpawnGate
	) async throws {
		let sessionID = request.sessionID
		let prefixDirectory = request.prefixDirectory
		try FileManager.default.createDirectory(
			at: paths.logsDirectory, withIntermediateDirectories: true)
		let logURL = paths.endfieldRuntimeLogFile
		if !FileManager.default.fileExists(atPath: logURL.path) {
			FileManager.default.createFile(atPath: logURL.path, contents: nil)
		}
		let logHandle = try FileHandle(forWritingTo: logURL)
		try logHandle.truncate(atOffset: 0)
		defer {
			// best effort: close runtime log handle
			try? logHandle.close()
		}

		let baseEnv = runtime.endfieldEnvironment(
			prefixDirectory: prefixDirectory, debugLogging: request.debugLogging)
		try await runtime.prepareEndfieldPrefix(
			at: prefixDirectory,
			gameDirectory: request.gameDirectory,
			environment: baseEnv,
			logHandle: logHandle,
			logURL: logURL,
			log: log,
			spawnGate: spawnGate
		)
		try requireLaunchOwnership(sessionID)

		let starterPath: String?
		if request.usesStepministrator || request.launchesThroughOfficialStarter {
			if request.usesStepministrator {
				try Self.syncStepministrator(
					from: request.support.stepministratorURL, into: prefixDirectory)
			}
			starterPath = try await starterInstaller.ensureInstalled(
				in: prefixDirectory,
				downloadsDirectory: paths.endfieldDownloadsDirectory(for: request.server),
				server: request.server
			)
			try requireLaunchOwnership(sessionID)
		} else {
			starterPath = nil
		}
		let dlssEnabled = !request.disabledPatches.contains(.kosmicKrispDLSS)
		try await runtime.applyEndfieldRegistry(
			EndfieldLaunchEnvironment.registryEntries(
				retinaEnabled: request.retinaMode, dlssEnabled: dlssEnabled),
			prefixDirectory: prefixDirectory,
			environment: baseEnv,
			logHandle: logHandle,
			log: log,
			spawnGate: spawnGate
		)
		try requireLaunchOwnership(sessionID)

		let plan = EndfieldLaunchEnvironment.plan(
			support: request.support,
			baseEnvironment: baseEnv,
			starterWindowsPath: starterPath,
			server: request.server,
			usesStepministrator: request.usesStepministrator,
			launchesThroughOfficialStarter: request.launchesThroughOfficialStarter,
			disabledPatches: request.disabledPatches,
			usesMetalPerformanceHUD: request.usesHUD,
			debugLogging: request.debugLogging
		)
		let processIdentifier = try runtime.spawnEndfield(
			plan, prefixDirectory: prefixDirectory, logHandle: logHandle, spawnGate: spawnGate)
		guard let lease = session?.lease else { throw CancellationError() }
		lifecycle.update(
			lease, to: .launchingGame(sessionID: sessionID, processIdentifier: processIdentifier))
		if request.usesGameMode {
			requestGameMode(on: true, sessionID: sessionID)
		}
		monitorPrefix(sessionID: sessionID)

		try await runtime.waitForEndfieldWindow(
			processIdentifier: processIdentifier, clock: clock)
		try requireLaunchOwnership(sessionID)
		lifecycle.update(
			lease, to: .runningGame(sessionID: sessionID, processIdentifier: processIdentifier))
		lifecycle.setStatus(.running)
		playtimeStatistics?.start(sessionID: sessionID, region: request.server)
	}

	private static func syncStepministrator(from source: URL, into prefix: URL) throws {
		let directory = prefix.appending(
			path: "drive_c/stepministrator", directoryHint: .isDirectory)
		try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
		let destination = directory.appending(path: "stepministrator.exe")
		let sourceData = try Data(contentsOf: source)
		if FileManager.default.fileExists(atPath: destination.path) {
			do {
				if try Data(contentsOf: destination) == sourceData { return }
			} catch {
				// Overwrite unreadable helper binary below.
			}
		}
		try sourceData.write(to: destination, options: .atomic)
	}
}
