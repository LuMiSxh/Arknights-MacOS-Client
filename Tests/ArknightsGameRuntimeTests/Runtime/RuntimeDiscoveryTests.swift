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
		let configuration = try makeRuntimeConfiguration(x86: makeRuntimeLane(version: "2.0.0"))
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
		let configuration = try makeRuntimeConfiguration(x86: makeRuntimeLane(version: "2.0.0"))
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

	@Test
	func aRuntimeThatStillShipsTheEndfieldLoaderVerifiesOnlyTheArknightsBundle() throws {
		let temporary = try TemporaryDirectory("RuntimeDiscoveryTests")
		defer { temporary.remove() }
		for name in ["Arknights.app", "Arknights Endfield.app"] {
			try FileManager.default.createDirectory(
				at: temporary.url.appending(path: "lib/wine/aarch64-unix/\(name)"),
				withIntermediateDirectories: true)
		}
		let interface = makePin(archive: Data()).interface
		let published = RuntimeManifest.Interface(
			executables: ["bin/wine64", "bin/wineserver", "bin/Endfield"],
			features: interface.features,
			requiredFiles: [],
			macDriver: "lib/wine/aarch64-unix/winemac.so",
			launcher: interface.launcher,
			dxmt: interface.dxmt
		)

		let bundle = try RuntimeInstaller.loaderBundleToVerify(
			interface: published, at: temporary.url)

		#expect(bundle.lastPathComponent == "Arknights.app")
	}
}
