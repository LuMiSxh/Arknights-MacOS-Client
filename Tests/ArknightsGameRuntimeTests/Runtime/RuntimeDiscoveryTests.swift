// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsRuntimeTestSupport
import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsGameInstallation
@testable import ArknightsGameRuntime

struct RuntimeDiscoveryTests {
	@Test
	func launchResolvesThePinnedVersionDirectoryInsteadOfTheNewestInstall() throws {
		let temporary = try TemporaryDirectory("RuntimeDiscoveryTests")
		defer { temporary.remove() }
		let paths = AppPaths(
			applicationSupportDirectory: temporary.url,
			runtimeSelection: RuntimeSelection(override: .x86))
		let configuration = try makeRuntimeConfiguration(version: "2.0.0")
		try makeInstalledRuntime(version: "1.0.0", lane: .x86, paths: paths)

		let directory = try GameSessionController.pinnedRuntimeVersionDirectory(
			paths: paths, lane: .x86, configuration: configuration)

		#expect(directory == paths.runtimeVersionDirectory(for: .x86, version: "2.0.0"))
	}

	@Test
	func launchRefusesWhenOnlyAnOlderRuntimeIsInstalled() throws {
		let temporary = try TemporaryDirectory("RuntimeDiscoveryTests")
		defer { temporary.remove() }
		let paths = AppPaths(
			applicationSupportDirectory: temporary.url,
			runtimeSelection: RuntimeSelection(override: .x86))
		let configuration = try makeRuntimeConfiguration(version: "2.0.0")
		try makeInstalledRuntime(version: "1.0.0", lane: .x86, paths: paths)

		do {
			_ = try GameSessionController.discoverRuntime(
				paths: paths,
				lane: .x86,
				configuration: configuration,
				compatibilityManager: GameCompatibilityManager())
			Issue.record("Runtime discovery should refuse an outdated runtime")
		} catch let error as WineRuntimeDiscoveryError {
			guard case .missingRuntime(let url) = error else {
				Issue.record("Unexpected discovery error: \(error)")
				return
			}
			#expect(url == paths.runtimeVersionDirectory(for: .x86, version: "2.0.0"))
		}
	}

	/// Only the pinned archive has known builds; a re-published version has another checksum.
	@Test(arguments: [("a", "11.17"), ("b", nil)])
	func componentsComeFromThePinOnlyForThePinnedArchive(
		installedDigit: String, expectedWine: String?
	) throws {
		let temporary = try TemporaryDirectory("RuntimeDiscoveryTests")
		defer { temporary.remove() }
		let paths = AppPaths(
			applicationSupportDirectory: temporary.url,
			runtimeSelection: RuntimeSelection(override: .x86))
		let directory = paths.runtimeVersionDirectory(for: .x86, version: "1.0.0")
		let bin = directory.appending(path: "bin", directoryHint: .isDirectory)
		try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
		let launcher = bin.appending(path: "Arknights")
		try Data("#!/bin/sh\n".utf8).write(to: launcher)
		try FileManager.default.setAttributes(
			[.posixPermissions: 0o755], ofItemAtPath: launcher.path)
		let sha256 = String(repeating: installedDigit, count: 64)
		try Data(
			#"{"architecture":"x86","runtime":{"version":"1.0.0","sha256":"\#(sha256)"}}"#.utf8
		).write(to: directory.appending(path: "RUNTIME.json"))

		let runtime = try GameSessionController.discoverRuntime(
			paths: paths, lane: .x86, configuration: try makeRuntimeConfiguration(),
			compatibilityManager: GameCompatibilityManager())

		#expect(runtime.version == "1.0.0")
		#expect(runtime.components?.wine.version == expectedWine)
	}
}
