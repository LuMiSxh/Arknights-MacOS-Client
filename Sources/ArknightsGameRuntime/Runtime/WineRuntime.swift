// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameInstallation
import Foundation

struct WineProcessExit: Sendable {
	let status: Int32
	let reason: Process.TerminationReason
}

struct WineLaunch: Sendable {
	let processIdentifier: Int32
	private let terminationTask: Task<WineProcessExit, Never>

	init(processIdentifier: Int32, terminationTask: Task<WineProcessExit, Never>) {
		self.processIdentifier = processIdentifier
		self.terminationTask = terminationTask
	}

	func waitUntilExit() async -> WineProcessExit {
		await terminationTask.value
	}
}

/// The installed Wine + DXMT build, discovered from the managed runtime's `RUNTIME.json`, and
/// the single entry point for launching, monitoring, and stopping the Windows game process.
struct WineRuntime: Sendable {
	let executableURL: URL
	let version: String
	let revision: String
	let runtimeArchitecture: String
	let lane: RuntimeLane?
	let gameIconBridgeURL: URL?
	/// Nil unless the installed archive is the pinned one.
	let components: RuntimeComponents?
	private let compatibilityManager: GameCompatibilityManager

	init(
		executableURL: URL,
		version: String,
		revision: String,
		runtimeArchitecture: String = String(localized: "Unknown"),
		lane: RuntimeLane? = nil,
		gameIconBridgeURL: URL? = nil,
		components: RuntimeComponents? = nil,
		compatibilityManager: GameCompatibilityManager
	) {
		self.executableURL = executableURL
		self.version = version
		self.revision = revision
		self.runtimeArchitecture = runtimeArchitecture
		self.lane = lane
		self.gameIconBridgeURL = gameIconBridgeURL
		self.components = components
		self.compatibilityManager = compatibilityManager
	}

	/// The directory above `bin/`, which holds the whole runtime tree.
	var runtimeRoot: URL {
		executableURL.deletingLastPathComponent().deletingLastPathComponent()
	}

	private var layout: RuntimeLayout { RuntimeLayout(lane: lane ?? .x86) }

	var dxmtPayloadDirectory: URL {
		runtimeRoot.appending(path: RuntimeLayout.dxmtDirectory, directoryHint: .isDirectory)
	}

	var dxmtLibraries: [String] { layout.dxmtLibraries }

	var loaderBundleURL: URL? {
		lane.flatMap { RuntimeLayout(lane: $0).loaderBundle }
			.map { runtimeRoot.appending(path: $0) }
	}

	var isNativeARMLane: Bool { lane == .arm }

	static let dllOverrides =
		"d3d10core,d3d11,dxgi=n,b;winemetal=b;dcomp,mscoree,mshtml="
	static let winebootDLLOverride = "winemac.drv=d"
	static let debugChannels = "-all,err+all"
	static let verboseDebugChannels =
		"+timestamp,+pid,-all,err+all,warn+module,+seh,+process,+exec,+loaddll,+winebrowser,+win,+system,+explorer,+macdrv"
	static func synchronizationEnvironment(
		for mode: WineSynchronizationMode
	) -> [String: String] {
		switch mode {
		case .msync: ["WINEMSYNC": "1"]
		case .esync: ["WINEESYNC": "1"]
		}
	}
	static let globalRegistryOverrides = [
		"d3d10core": "native,builtin",
		"d3d11": "native,builtin",
		"dxgi": "native,builtin",
		"winemetal": "builtin",
		"dcomp": "",
		"mscoree": "",
		"mshtml": "",
	]
	static let inheritedEnvironmentKeys = ["LANG", "LC_ALL", "LC_CTYPE", "__CF_USER_TEXT_ENCODING"]
	static let crashDialogRegistryKey = "HKCU\\Software\\Wine\\WineDbg"
	static let crashDialogRegistryValue = "ShowCrashDialog"
	static let macDriverRegistryKey = "HKCU\\Software\\Wine\\Mac Driver"
	static let preciseScrollingRegistryValue = "UsePreciseScrolling"
	static let normalizedScrollingRegistryData = "n"
	static let leftCommandIsCtrlRegistryValue = "LeftCommandIsCtrl"
	static let rightCommandIsCtrlRegistryValue = "RightCommandIsCtrl"
	static let isolatedUserDirectoryNames = [
		"Desktop", "Documents", "Downloads", "Music", "Pictures", "Movies", "Templates",
	]

	static func discover(
		runtimeRoot: URL,
		configurationURL: URL,
		pin: PinnedRuntime,
		fileManager: FileManager = .default,
		compatibilityManager: GameCompatibilityManager
	) throws -> WineRuntime {
		let executable = runtimeRoot.appending(path: RuntimeLayout.launcher)
		guard fileManager.isExecutableFile(atPath: executable.path) else {
			throw WineRuntimeDiscoveryError.missingExecutable(executable)
		}
		let manifest: RuntimeManifest
		do {
			let data = try Data(contentsOf: configurationURL)
			manifest = try JSONDecoder().decode(RuntimeManifest.self, from: data)
		} catch let error as DecodingError {
			throw WineRuntimeDiscoveryError.invalidConfiguration(
				configurationURL, error.localizedDescription
			)
		} catch {
			throw WineRuntimeDiscoveryError.unreadableConfiguration(
				configurationURL, error.localizedDescription
			)
		}
		guard !manifest.runtime.sha256.isEmpty else {
			throw WineRuntimeDiscoveryError.invalidConfiguration(
				configurationURL,
				"runtime.sha256 must not be empty"
			)
		}
		return WineRuntime(
			executableURL: executable,
			version: manifest.runtime.version,
			revision: manifest.revision,
			runtimeArchitecture: manifest.architecture.label,
			lane: manifest.architecture,
			gameIconBridgeURL: Bundle.main.resourceURL?.appending(
				path: "Compatibility/GameIcon/GameIconBridge.dylib"),
			components: manifest.runtime.sha256 == pin.sha256 ? pin.components : nil,
			compatibilityManager: compatibilityManager
		)
	}

	@concurrent
	func launch(
		gameExecutable: URL,
		prefixDirectory: URL,
		gameArguments: [String] = [],
		displayConfiguration: WineDisplayConfiguration,
		graphicsDiagnostics: Bool = false,
		debugLogging: Bool = false,
		metalPerformanceHUDEnabled: Bool = false,
		synchronizationMode: WineSynchronizationMode = .msync,
		frameRateLimit: GameFrameRateLimit?,
		runtimeEnvironmentOverrides: [String: String] = [:],
		profile: PublisherRuntimeProfile = .standard,
		sessionID: UUID? = nil,
		server: GameRegion? = nil,
		gameIconURL: URL? = nil,
		logURL: URL,
		log: LauncherLog? = nil,
		spawnGate: WineProcessSpawnGate = WineProcessSpawnGate()
	) async throws -> WineLaunch {
		let launchStarted = ContinuousClock.now
		let fileManager = FileManager.default
		try Self.ensurePrefixSkeleton(at: prefixDirectory, fileManager: fileManager)
		var mutablePrefixDirectory = prefixDirectory
		var prefixValues = URLResourceValues()
		prefixValues.isExcludedFromBackup = true
		do {
			try mutablePrefixDirectory.setResourceValues(prefixValues)
		} catch {
			log?.warning(.prefix, "backup-exclusion-failed", error: error)
		}

		let logHandle = try Self.openRuntimeLog(at: logURL, fileManager: fileManager)
		defer { logHandle.closeFile() }
		logHandle.appendLaunchLogLine(
			Self.runtimeLogHeader(
				sessionID: sessionID,
				lane: lane,
				server: server,
				runtimeRevision: revision,
				macOSVersion: ProcessInfo.processInfo.operatingSystemVersion
			),
			log: log
		)
		RuntimePerformanceLog.write(
			stage: "filesystem", since: launchStarted, to: logHandle, log: log)
		let compatibilityChanges: GameCompatibilityChanges
		do {
			compatibilityChanges = try compatibilityManager.prepareForLaunch(
				in: gameExecutable.deletingLastPathComponent()
			)
		} catch {
			throw GameRuntimeError.mappingCompatibilityFailure(error)
		}
		for identifier in compatibilityChanges.installed {
			logHandle.appendLaunchLogLine(
				"Arknights Client: enabled compatibility component \(identifier).\n", log: log)
		}
		for identifier in compatibilityChanges.removed {
			logHandle.appendLaunchLogLine(
				"Arknights Client: removed retired compatibility component \(identifier).\n",
				log: log)
		}
		RuntimePerformanceLog.write(
			stage: "compatibility", since: launchStarted, to: logHandle, log: log)

		var environment = runtimeEnvironment(
			prefixDirectory: prefixDirectory,
			graphicsDiagnostics: graphicsDiagnostics,
			frameRateLimit: frameRateLimit,
			synchronizationMode: synchronizationMode,
			debugLogging: debugLogging
		)
		// MoltenVK dumps every supported extension at its default level. Keep normal launches to
		// errors; debug logging and graphics diagnostics keep their detail.
		if !debugLogging && !graphicsDiagnostics {
			environment["MVK_CONFIG_LOG_LEVEL"] = "1"
		}
		environment.merge(runtimeEnvironmentOverrides) { _, value in value }
		environment.merge(profile.launchEnvironment) { _, value in value }
		environment["WINEDLLOVERRIDES"] = Self.dllOverrides
		try await preparePrefixIfNeeded(
			at: prefixDirectory,
			gameDirectory: gameExecutable.deletingLastPathComponent(),
			logsDirectory: logURL.deletingLastPathComponent(),
			environment: environment,
			logHandle: logHandle,
			logURL: logURL,
			log: log,
			spawnGate: spawnGate
		)
		RuntimePerformanceLog.write(
			stage: "prefix", since: launchStarted, to: logHandle, log: log)
		if let registryStep = profile.registryStep {
			let stepOffset = Self.runtimeLogOffset(logURL, log: log)
			do {
				try await applyRegistryStep(
					registryStep,
					prefixDirectory: prefixDirectory,
					environment: environment,
					logHandle: logHandle,
					spawnGate: spawnGate,
					log: log
				)
			} catch is CancellationError {
				throw CancellationError()
			} catch {
				Self.logWineStepFailure(
					step: registryStep.name,
					status: nil,
					errors: Self.wineErrorsSince(stepOffset, in: logURL, log: log),
					log: log
				)
				throw error
			}
		}
		environment.removeValue(forKey: "WINEDLLOVERRIDES")
		let displayStepOffset = Self.runtimeLogOffset(logURL, log: log)
		do {
			try await applyDisplayConfiguration(
				displayConfiguration,
				prefixDirectory: prefixDirectory,
				environment: environment,
				logHandle: logHandle,
				log: log,
				spawnGate: spawnGate
			)
		} catch is CancellationError {
			throw CancellationError()
		} catch {
			Self.logWineStepFailure(
				step: "display-configuration",
				status: nil,
				errors: Self.wineErrorsSince(displayStepOffset, in: logURL, log: log),
				log: log
			)
			throw error
		}
		RuntimePerformanceLog.write(
			stage: "display", since: launchStarted, to: logHandle, log: log)
		environment[AppConstants.Runtime.browserScaleFactorEnvironmentKey] = String(
			displayConfiguration.browserScaleFactor
		)
		if displayConfiguration.metalFXUpscalingEnabled {
			environment[AppConstants.Runtime.metalFXSpatialUpscalingEnvironmentKey] = "1"
		}
		if metalPerformanceHUDEnabled {
			environment["MTL_HUD_ENABLED"] = "1"
		}
		for (key, value) in gameIconEnvironment(customIconURL: gameIconURL) {
			environment[key] = value
		}
		if isNativeARMLane {
			// The SDK login view is Qt WebEngine 5.15 (Chromium 87), whose AppContainer
			// setup is unavailable in the ARM64EC Wine build. The game throws when the
			// browser process dies, so disable the sandbox on this lane only.
			environment["QTWEBENGINE_DISABLE_SANDBOX"] = "1"
			environment["QTWEBENGINE_CHROMIUM_FLAGS"] = "--no-sandbox --disable-gpu"
			environment[AppConstants.Runtime.runtimeLaneEnvironmentKey] = "arm"
			// V8 relies on x86 total store order for its compressed pointers. FEX only
			// emulates scalar TSO by default; enable the vector and memcpy variants and
			// keep the unsafe half-barrier backpatching disabled.
			environment["FEX_TSOENABLED"] = "1"
			environment["FEX_VECTORTSOENABLED"] = "1"
			environment["FEX_MEMCPYSETTSOENABLED"] = "1"
			environment["FEX_HALFBARRIERTSOENABLED"] = "0"
		}
		let process = Process()
		process.executableURL = executableURL
		process.arguments = [Self.windowsGamePath(for: gameExecutable)] + gameArguments
		process.currentDirectoryURL = gameExecutable.deletingLastPathComponent()
		process.environment = environment
		process.standardOutput = logHandle
		process.standardError = logHandle
		let (terminationStatuses, terminationContinuation) = AsyncStream<WineProcessExit>
			.makeStream(
				bufferingPolicy: .bufferingNewest(1)
			)
		process.terminationHandler = { process in
			terminationContinuation.yield(
				WineProcessExit(
					status: process.terminationStatus, reason: process.terminationReason)
			)
			terminationContinuation.finish()
		}
		try spawnGate.runIfAllowed(process: process) { try process.run() }
		if let helperProcess = profile.helperProcess {
			let controller = Process()
			controller.executableURL = executableURL
			controller.arguments = helperProcess.arguments
			controller.currentDirectoryURL = gameExecutable.deletingLastPathComponent()
			controller.environment = helperProcess.environment(from: environment)
			controller.standardOutput = logHandle
			controller.standardError = logHandle
			do {
				try spawnGate.runIfAllowed(process: controller) { try controller.run() }
			} catch is CancellationError {
				process.terminate()
				throw CancellationError()
			} catch {
				process.terminate()
				logHandle.appendLaunchLogLine(
					"Arknights Client: helper process failed: \(error)\n", log: log)
				throw GameRuntimeError.launchHelperFailed(String(describing: error))
			}
		}
		RuntimePerformanceLog.write(
			stage: "process", since: launchStarted, to: logHandle, log: log)

		let terminationTask = Task {
			for await exit in terminationStatuses { return exit }
			// The stream ended without a termination status; never report that as a clean exit.
			return WineProcessExit(status: -1, reason: .uncaughtSignal)
		}
		return WineLaunch(
			processIdentifier: process.processIdentifier,
			terminationTask: terminationTask
		)
	}

	static func windowsGamePath(for executable: URL) -> String {
		"G:\\" + executable.lastPathComponent
	}

	/// The first line of each launch's runtime log, matching the launcher log's session ID.
	static func runtimeLogHeader(
		sessionID: UUID?,
		lane: RuntimeLane?,
		server: GameRegion?,
		runtimeRevision: String,
		macOSVersion: OperatingSystemVersion
	) -> String {
		let macos =
			"\(macOSVersion.majorVersion).\(macOSVersion.minorVersion).\(macOSVersion.patchVersion)"
		let values = [
			("session", sessionID?.uuidString ?? "none"),
			("lane", lane?.rawValue ?? "none"),
			("server", server?.rawValue ?? "none"),
			("runtime", runtimeRevision),
			("macos", macos),
		]
		let fields = values.map { "\($0.0)=\(logFieldValue($0.1))" }
		return "Arknights Client \(fields.joined(separator: " "))\n"
	}

}

extension FileHandle {
	/// Appends one launch-log line. Logging is best effort: a failed write is recorded, never thrown.
	func appendLaunchLogLine(_ line: String, log: LauncherLog?) {
		do {
			try write(contentsOf: Data(line.utf8))
		} catch {
			log?.error(.session, "launch-log-write-failed", error: error)
		}
	}
}

enum RuntimePerformanceLog {
	static func write(
		stage: String,
		since start: ContinuousClock.Instant,
		to handle: FileHandle,
		log: LauncherLog?,
		now: ContinuousClock.Instant = .now
	) {
		let components = start.duration(to: now).components
		let seconds = Double(components.seconds) + Double(components.attoseconds) / 1e18
		let line = String(
			format: "Arknights Client timing stage=%@ elapsed=%.3fs\n",
			stage,
			max(0, seconds)
		)
		handle.appendLaunchLogLine(line, log: log)
	}
}
