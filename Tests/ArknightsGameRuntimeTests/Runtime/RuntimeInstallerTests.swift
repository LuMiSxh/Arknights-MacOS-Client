// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import ArknightsTestSupport
import CryptoKit
import Foundation
import Synchronization
import Testing

@testable import ArknightsGameRuntime

private func runtimeArchive(launcherTarget: String = "wine64") -> Data {
	var builder = TarBuilder()
	builder.directory("Runtime")
	builder.directory("Runtime/bin")
	builder.append(name: "Runtime/bin/wine64", mode: 0o755, content: Data("wine64".utf8))
	builder.append(
		name: "Runtime/bin/wineserver", mode: 0o755, content: Data("wineserver".utf8))
	builder.append(name: "Runtime/bin/Arknights", typeFlag: 0x32, linkName: launcherTarget)
	builder.directory("Runtime/DXMT/x64")
	for library in ["d3d10core.dll", "d3d11.dll", "dxgi.dll", "winemetal.dll"] {
		builder.append(name: "Runtime/DXMT/x64/\(library)", content: Data("dxmt".utf8))
	}
	builder.append(name: "Runtime/NOTICE.md", content: Data("notice".utf8))
	builder.append(name: "Runtime/Licenses/MIT.txt", content: Data("mit".utf8))
	builder.finish()
	return xzCompressed(builder.data)
}

struct RuntimeInstallerTests {
	@Test
	func installsThePinnedRuntimeAndRemovesTheOldLaneVersion() async throws {
		let temporary = try TemporaryDirectory("RuntimeInstallerInstall")
		defer { temporary.remove() }
		let archive = runtimeArchive()
		let route = StubURLProtocol.Route()
		route.handler = { request in
			(makeHTTPResponse(url: request.url!, status: 200), archive)
		}
		let paths = makeInstallerPaths(temporary)
		let installer = makeInstaller(paths: paths, route: route)
		let oldVersion = paths.runtimeVersionDirectory(for: .x86, version: "0.9.0")
		try FileManager.default.createDirectory(at: oldVersion, withIntermediateDirectories: true)

		let legacyPart = paths.runtimeDownloadsDirectory.appending(path: "old.part")
		let laneDownloads = paths.runtimeDownloadsDirectory(for: .x86)
		let otherLanePart = paths.runtimeDownloadsDirectory(for: .arm).appending(path: "x.part")
		try FileManager.default.createDirectory(
			at: otherLanePart.deletingLastPathComponent(), withIntermediateDirectories: true)
		try Data("legacy".utf8).write(to: legacyPart)
		try Data("arm".utf8).write(to: otherLanePart)

		let installed = try await installer.install(pin: makePin(archive: archive)) { _ in }

		#expect(installed.lane == .x86)
		#expect(installed.version == "1.0.0")
		#expect(
			FileManager.default.isExecutableFile(
				atPath: installed.directory.appending(path: "bin/wine64").path))
		#expect(
			FileManager.default.fileExists(
				atPath: installed.directory.appending(path: "DXMT/x64/d3d11.dll").path))
		#expect(
			FileManager.default.fileExists(
				atPath: installed.directory.appending(path: "NOTICE.md").path))
		#expect(
			FileManager.default.fileExists(
				atPath: installed.directory.appending(path: "Licenses/MIT.txt").path))
		#expect(
			(try FileManager.default.destinationOfSymbolicLink(
				atPath: installed.directory.appending(path: "bin/Arknights").path)) == "wine64")
		#expect(!FileManager.default.fileExists(atPath: oldVersion.path))
		#expect(!FileManager.default.fileExists(atPath: laneDownloads.path))
		#expect(!FileManager.default.fileExists(atPath: legacyPart.path))
		#expect(FileManager.default.fileExists(atPath: otherLanePart.path))

		let record = try JSONSerialization.jsonObject(
			with: Data(contentsOf: installed.directory.appending(path: "RUNTIME.json")))
		#expect(
			record as? NSDictionary == [
				"architecture": "x86",
				"runtime": ["version": "1.0.0", "sha256": sha256Hex(archive)],
			])
	}

	/// The ARM lane needs a signed loader bundle, which this tree does not have.
	@Test(arguments: [
		(RuntimeLane.x86, "wineserver", "invalid launcher symlink"),
		(.arm, "wine64", "missing loader bundle: lib/wine/aarch64-unix/Arknights.app"),
	])
	func rejectsATreeThatLacksTheLayout(
		lane: RuntimeLane, launcherTarget: String, reason: String
	) async throws {
		let temporary = try TemporaryDirectory("RuntimeInstallerLayout")
		defer { temporary.remove() }
		let archive = runtimeArchive(launcherTarget: launcherTarget)
		let route = StubURLProtocol.Route()
		route.handler = { request in
			(makeHTTPResponse(url: request.url!, status: 200), archive)
		}
		let installer = makeInstaller(
			paths: makeInstallerPaths(temporary), route: route,
			macOSVersion: OperatingSystemVersion(majorVersion: 26, minorVersion: 5, patchVersion: 0)
		)

		await #expect(throws: RuntimeInstallError.invalidLayout(reason)) {
			try await installer.install(pin: makePin(archive: archive, lane: lane)) { _ in }
		}
	}

	/// A held lease means another launcher process is installing that lane.
	@Test(arguments: [nil, RuntimeLane.arm])
	func startupRemovesTheStagingLeftoversOfEveryLaneThatIsNotInstalling(
		installing: RuntimeLane?
	) async throws {
		let temporary = try TemporaryDirectory("RuntimeInstallerStaging")
		defer { temporary.remove() }
		let paths = makeInstallerPaths(temporary)
		let staging = paths.runtimeStagingRoot
		let legacy = staging.appending(path: UUID().uuidString)
		let x86 = staging.appending(path: "x86/\(UUID().uuidString)")
		let arm = staging.appending(path: "arm/\(UUID().uuidString)")
		for folder in [legacy, x86, arm] {
			try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
		}
		let log = LauncherLog(fileURL: temporary.url.appending(path: "session.log"))

		if let installing {
			try await withInstallLease(at: paths.runtimeLeaseDirectory(for: installing)) { _ in
				await RuntimeInstaller.removeStaleStaging(paths: paths, log: log)
			}
		} else {
			await RuntimeInstaller.removeStaleStaging(paths: paths, log: log)
		}

		#expect(!FileManager.default.fileExists(atPath: legacy.path))
		#expect(!FileManager.default.fileExists(atPath: x86.path))
		#expect(FileManager.default.fileExists(atPath: arm.path) == (installing == .arm))
	}

	@Test
	func rejectsAnArchiveWithTheWrongHashAndDeletesThePart() async throws {
		let temporary = try TemporaryDirectory("RuntimeInstallerHash")
		defer { temporary.remove() }
		let archive = runtimeArchive()
		let route = StubURLProtocol.Route()
		route.handler = { request in
			(makeHTTPResponse(url: request.url!, status: 200), archive)
		}
		let paths = makeInstallerPaths(temporary)
		let installer = makeInstaller(paths: paths, route: route)
		let pin = makePin(archive: archive, sha256: String(repeating: "0", count: 64))

		await #expect(throws: RuntimeInstallError.hashMismatch) {
			try await installer.install(pin: pin) { _ in }
		}
		let laneDownloads = paths.runtimeDownloadsDirectory(for: pin.lane)
		let part = laneDownloads.appending(path: "\(pin.sha256).part")
		#expect(!FileManager.default.fileExists(atPath: part.path))
	}

	@Test
	func resumesAPartialDownloadWithARangeRequest() async throws {
		let temporary = try TemporaryDirectory("RuntimeInstallerResume")
		defer { temporary.remove() }
		let archive = runtimeArchive()
		let split = archive.count / 2
		let prefix = archive.prefix(split)
		let suffix = archive.suffix(from: split)
		let pin = makePin(archive: archive)
		let route = StubURLProtocol.Route()
		route.handler = { request in
			#expect(request.value(forHTTPHeaderField: "Range") == "bytes=\(split)-")
			return (
				makeHTTPResponse(
					url: request.url!, status: 206,
					headers: [
						"Content-Range": "bytes \(split)-\(archive.count - 1)/\(archive.count)"
					]),
				Data(suffix)
			)
		}
		let paths = makeInstallerPaths(temporary)
		try FileManager.default.createDirectory(
			at: paths.runtimeDownloadsDirectory(for: .x86), withIntermediateDirectories: true)
		try Data(prefix).write(
			to: paths.runtimeDownloadsDirectory(for: .x86).appending(path: "\(pin.sha256).part"))
		let installer = makeInstaller(paths: paths, route: route)

		let installed = try await installer.install(pin: pin) { _ in }

		#expect(installed.version == "1.0.0")
		#expect(route.requestCount == 1)
	}

	@Test
	func aRedirectDowngradingToHTTPIsRejected() async throws {
		let temporary = try TemporaryDirectory("RuntimeInstallerRedirect")
		defer { temporary.remove() }
		let archive = runtimeArchive()
		let route = StubURLProtocol.Route()
		route.redirectURL = URL(string: "http://download.test/runtime.tar.xz")!
		route.handler = { request in
			(makeHTTPResponse(url: request.url!, status: 200), archive)
		}
		let installer = makeInstaller(paths: makeInstallerPaths(temporary), route: route)

		var failure: RuntimeInstallError?
		do {
			_ = try await installer.install(pin: makePin(archive: archive)) { _ in }
		} catch {
			failure = error as? RuntimeInstallError
		}

		guard case .downloadFailed(let detail) = failure else {
			Issue.record("expected a download failure, got \(String(describing: failure))")
			return
		}
		#expect(detail.contains("redirectRejected"))
		#expect(route.requestCount == 1)
	}

	@Test
	func aDownloadThatReceivesNothingReportsAStall() async throws {
		let temporary = try TemporaryDirectory("RuntimeInstallerStall")
		defer { temporary.remove() }
		let archive = runtimeArchive()
		let stalled = DispatchSemaphore(value: 0)
		let route = StubURLProtocol.Route()
		route.handler = { request in
			// Holds the response until the ticker has reported the stall. The bound only
			// prevents a hang when the stall is never reported.
			_ = stalled.wait(timeout: .now() + .seconds(30))
			return (makeHTTPResponse(url: request.url!, status: 200), archive)
		}
		// The recording clock advances by each requested sleep, so the ticker ages the download
		// without real waiting.
		let installer = makeInstaller(
			paths: makeInstallerPaths(temporary), route: route, clock: RecordingClock())

		let sawStall = Mutex(false)
		_ = try await installer.install(pin: makePin(archive: archive)) { progress in
			guard progress.phase == .downloading, progress.isTransferStalled else { return }
			sawStall.withLock { $0 = true }
			stalled.signal()
		}

		#expect(sawStall.withLock { $0 })
	}

	@Test
	func aFailedInstallLeavesTheOldLaneVersionInPlace() async throws {
		let temporary = try TemporaryDirectory("RuntimeInstallerFailure")
		defer { temporary.remove() }
		let archive = runtimeArchive()
		let route = StubURLProtocol.Route()
		route.handler = { request in
			(makeHTTPResponse(url: request.url!, status: 200), archive)
		}
		let paths = makeInstallerPaths(temporary)
		let installer = makeInstaller(paths: paths, route: route)
		let oldVersion = paths.runtimeVersionDirectory(for: .x86, version: "0.9.0")
		try FileManager.default.createDirectory(at: oldVersion, withIntermediateDirectories: true)
		let pin = makePin(archive: archive, sha256: String(repeating: "0", count: 64))

		await #expect(throws: RuntimeInstallError.hashMismatch) {
			try await installer.install(pin: pin) { _ in }
		}
		#expect(FileManager.default.fileExists(atPath: oldVersion.path))
		#expect(
			RuntimeStore(
				paths: paths,
				selectionStore: RuntimeSelectionStore(fileURL: paths.runtimeSelectionFile)
			).installedVersion(for: .x86) == nil)
	}
}
