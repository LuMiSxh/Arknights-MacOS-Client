// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

/// The runtime files that Endfield needs beyond Arknights. The value exists only when the ARM
/// runtime ships the whole set, so a holder never checks the pieces one by one.
struct EndfieldRuntimeSupport: Sendable, Equatable {
	let executableURL: URL
	let loaderBundleURL: URL
	let stepministratorURL: URL
	let vulkanICDURL: URL

	static let stepministratorPath = "lib/wine/aarch64-windows/stepministrator.exe"
	static let vulkanICDPath = "share/vulkan/icd.d/kosmickrisp_mesa_icd.aarch64.json"

	static func discover(
		runtimeRoot: URL,
		lane: RuntimeLane,
		interface: RuntimeManifest.Interface,
		fileManager: FileManager
	) -> EndfieldRuntimeSupport? {
		guard lane == .arm, let loaderPath = interface.endfieldLoaderPath else { return nil }
		let executable = runtimeRoot.appending(path: RuntimeManifest.Interface.endfieldExecutable)
		let loader = runtimeRoot.appending(path: loaderPath)
		let stepministrator = runtimeRoot.appending(path: stepministratorPath)
		let icd = runtimeRoot.appending(path: vulkanICDPath)
		var isDirectory: ObjCBool = false
		guard fileManager.isExecutableFile(atPath: executable.path),
			fileManager.fileExists(atPath: loader.path, isDirectory: &isDirectory),
			isDirectory.boolValue,
			fileManager.fileExists(atPath: stepministrator.path),
			fileManager.fileExists(atPath: icd.path)
		else { return nil }
		return EndfieldRuntimeSupport(
			executableURL: executable,
			loaderBundleURL: loader,
			stepministratorURL: stepministrator,
			vulkanICDURL: icd
		)
	}
}
