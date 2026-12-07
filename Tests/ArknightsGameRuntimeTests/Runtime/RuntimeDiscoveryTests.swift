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

	@Test(arguments: EndfieldPiece.omissions)
	func endfieldSupportNeedsEveryPiece(missing: EndfieldPiece?) throws {
		let temporary = try TemporaryDirectory("RuntimeDiscoveryTests")
		defer { temporary.remove() }
		let interface = makeEndfieldInterface()
		try writeEndfieldPieces(except: missing, under: temporary.url)

		let support = EndfieldRuntimeSupport.discover(
			runtimeRoot: temporary.url, lane: .arm, interface: interface,
			fileManager: .default)

		#expect((support != nil) == (missing == nil))
		if let support {
			#expect(
				support.loaderBundleURL
					== temporary.url.appending(path: "lib/wine/aarch64-unix/Arknights Endfield.app")
			)
		}
	}

	@Test
	func endfieldSupportIsNeverOfferedOnTheX86Lane() throws {
		let temporary = try TemporaryDirectory("RuntimeDiscoveryTests")
		defer { temporary.remove() }
		try writeEndfieldPieces(except: nil, under: temporary.url)

		#expect(
			EndfieldRuntimeSupport.discover(
				runtimeRoot: temporary.url, lane: .x86, interface: makeEndfieldInterface(),
				fileManager: .default) == nil)
	}

	@Test(arguments: [true, false])
	func aDeclaredEndfieldLoaderBundleMustExist(bundleExists: Bool) throws {
		let temporary = try TemporaryDirectory("RuntimeDiscoveryTests")
		defer { temporary.remove() }
		try writeEndfieldPieces(except: bundleExists ? nil : .loaderBundle, under: temporary.url)

		let bundles = Result {
			try RuntimeInstaller.loaderBundlesToVerify(
				interface: makeEndfieldInterface(), at: temporary.url)
		}

		switch bundles {
		case .success(let urls):
			#expect(bundleExists)
			#expect(urls.map(\.lastPathComponent) == ["Arknights.app", "Arknights Endfield.app"])
		case .failure:
			#expect(!bundleExists)
		}
	}
}

enum EndfieldPiece {
	case executable, loaderBundle, stepministrator, vulkanICD

	/// `nil` is the complete set; every other value omits that one piece.
	static let omissions: [EndfieldPiece?] = [
		nil, .executable, .loaderBundle, .stepministrator, .vulkanICD,
	]
}

private func makeEndfieldInterface() -> RuntimeManifest.Interface {
	let interface = makePin(archive: Data()).interface
	return RuntimeManifest.Interface(
		executables: ["bin/wine64", "bin/wineserver", "bin/Endfield"],
		features: interface.features,
		requiredFiles: [],
		macDriver: "lib/wine/aarch64-unix/winemac.so",
		launcher: interface.launcher,
		dxmt: interface.dxmt
	)
}

private func writeEndfieldPieces(except missing: EndfieldPiece?, under root: URL) throws {
	let fileManager = FileManager.default
	let files: [(EndfieldPiece, String, Bool)] = [
		(.executable, "bin/Endfield", true),
		(.stepministrator, EndfieldRuntimeSupport.stepministratorPath, false),
		(.vulkanICD, EndfieldRuntimeSupport.vulkanICDPath, false),
	]
	for (piece, path, executable) in files where piece != missing {
		let url = root.appending(path: path)
		try fileManager.createDirectory(
			at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
		try Data("x".utf8).write(to: url)
		if executable {
			try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
		}
	}
	let loaders = ["Arknights.app"] + (missing == .loaderBundle ? [] : ["Arknights Endfield.app"])
	for name in loaders {
		try fileManager.createDirectory(
			at: root.appending(path: "lib/wine/aarch64-unix/\(name)"),
			withIntermediateDirectories: true)
	}
}
