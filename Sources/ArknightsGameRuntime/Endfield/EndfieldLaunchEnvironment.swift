// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

/// Builds the KosmicKrisp + DXMT/NGX environment, registry entries, and `stepministrator` launch
/// arguments for Arknights: Endfield on the native ARM64 lane.
package struct EndfieldLaunchPlan: Sendable, Equatable {
	package let executableURL: URL
	package let arguments: [String]
	package let environment: [String: String]
}

enum EndfieldLaunchEnvironment {
	static let stepministratorWindowsPath = "C:\\stepministrator\\stepministrator.exe"
	static let gameWindowsExecutable = "G:\\\(AppConstants.Endfield.executableName)"
	static let dlssOverrides = "dxgi,nvapi64,nvngx=n;winemetal=b;dcomp,mscoree,mshtml="
	static let plainVulkanOverrides = "winemetal=b;dcomp,mscoree,mshtml="

	static func plan(
		support: EndfieldRuntimeSupport,
		baseEnvironment: [String: String],
		starterWindowsPath: String?,
		server: EndfieldServer,
		usesStepministrator: Bool,
		launchesThroughOfficialStarter: Bool = false,
		disabledPatches: Set<RuntimePatch>,
		usesMetalPerformanceHUD: Bool,
		debugLogging: Bool
	) -> EndfieldLaunchPlan {
		var env = baseEnvironment
		env["WINEPRELOADERAPPNAME"] = AppConstants.Endfield.applicationName
		env["VK_DRIVER_FILES"] = support.vulkanICDURL.path
		env["WINEMSYNC"] = "1"
		env["DXMT_SHADER_CACHE"] = "1"
		env["DXMT_LOG_LEVEL"] = debugLogging ? "info" : "error"
		env[AppConstants.Runtime.fullscreenEnvironmentKey] = "1"
		env["FEX_MAXINST"] = "5000"
		env["FEX_MULTIBLOCK"] = "1"
		env["WINE_DARWIN_SPARSE_READ"] = "1"

		for patch in RuntimePatch.allCases
		where patch.lanes.contains(.arm) && patch.games.contains(.endfield) {
			guard let key = RuntimePatchEnvironment.key(for: patch) else { continue }
			env[key] = disabledPatches.contains(patch) ? "0" : "1"
		}

		let dlssEnabled = !disabledPatches.contains(.kosmicKrispDLSS)
		if dlssEnabled {
			env["WINE_NGX_SIGNER"] = "1"
			env["DXMT_ENABLE_NVEXT"] = "1"
			env["WINEDLLOVERRIDES"] = dlssOverrides
			env["DXMT_CONFIG"] =
				"dxgi.customVendorId=\(AppConstants.Endfield.spoofedGPUVendorID);"
				+ "dxgi.customDeviceId=\(AppConstants.Endfield.spoofedGPUDeviceID);"
				+ "dxgi.customDeviceDesc=\(AppConstants.Endfield.spoofedGPUName)"
			env["LMISXH_AKMOCL_KK_GPU_VENDOR_ID"] = AppConstants.Endfield.spoofedGPUVendorID
			env["LMISXH_AKMOCL_KK_GPU_DEVICE_ID"] = AppConstants.Endfield.spoofedGPUDeviceID
			env["LMISXH_AKMOCL_KK_GPU_NAME"] = AppConstants.Endfield.spoofedGPUName
			env["LMISXH_AKMOCL_KK_GPU_DRIVER_VERSION"] =
				AppConstants.Endfield.spoofedGPUDriverVersion
		} else {
			env.removeValue(forKey: "WINE_NGX_SIGNER")
			env.removeValue(forKey: "DXMT_ENABLE_NVEXT")
			env.removeValue(forKey: "DXMT_CONFIG")
			env.removeValue(forKey: "LMISXH_AKMOCL_KK_GPU_VENDOR_ID")
			env.removeValue(forKey: "LMISXH_AKMOCL_KK_GPU_DEVICE_ID")
			env.removeValue(forKey: "LMISXH_AKMOCL_KK_GPU_NAME")
			env.removeValue(forKey: "LMISXH_AKMOCL_KK_GPU_DRIVER_VERSION")
			env["WINEDLLOVERRIDES"] = plainVulkanOverrides
		}

		if usesMetalPerformanceHUD {
			env["MTL_HUD_ENABLED"] = "1"
		} else {
			env.removeValue(forKey: "MTL_HUD_ENABLED")
		}

		let gameArgs = [
			"-launcher_lang=\(server.languageArgument)",
			"-launcher_sub_channel=\(server.subChannelArgument)",
		]
		let arguments: [String]
		if usesStepministrator, let starterWindowsPath {
			arguments =
				[
					stepministratorWindowsPath,
					starterWindowsPath,
					gameWindowsExecutable,
				] + gameArgs
		} else if launchesThroughOfficialStarter, let starterWindowsPath {
			arguments = [starterWindowsPath] + gameArgs
		} else {
			arguments = [gameWindowsExecutable] + gameArgs
		}

		return EndfieldLaunchPlan(
			executableURL: support.executableURL,
			arguments: arguments,
			environment: env
		)
	}

	static func registryEntries(retinaEnabled: Bool, dlssEnabled: Bool) -> [WineRegistryEntry] {
		var entries = [
			WineRegistryEntry(
				key: "HKCU\\Software\\Wine\\Mac Driver",
				name: "RetinaMode",
				kind: .string(retinaEnabled ? "y" : "n")
			),
			WineRegistryEntry(
				key: "HKCU\\Software\\Wine\\Mac Driver",
				name: "UsePreciseScrolling",
				kind: .string("n")
			),
		]
		if dlssEnabled {
			entries.append(
				WineRegistryEntry(
					key: "HKLM\\SYSTEM\\CurrentControlSet\\Services\\nvlddmkm",
					name: "RealTimeRunlist",
					kind: .dword(1)
				))
		}
		return entries
	}
}
