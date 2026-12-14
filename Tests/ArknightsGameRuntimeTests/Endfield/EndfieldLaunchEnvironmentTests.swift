// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation
import Testing

@testable import ArknightsGameRuntime

@Suite("Endfield launch environment")
struct EndfieldLaunchEnvironmentTests {
	private static let support = EndfieldRuntimeSupport(
		executableURL: URL(filePath: "/Runtime/bin/Endfield"),
		loaderBundleURL: URL(filePath: "/Runtime/lib/wine/aarch64-unix/Arknights Endfield.app"),
		stepministratorURL: URL(filePath: "/Runtime/lib/wine/aarch64-windows/stepministrator.exe"),
		vulkanICDURL: URL(filePath: "/Runtime/share/vulkan/icd.d/kosmickrisp_mesa_icd.aarch64.json")
	)

	@Test
	func dlssPatchGateEnabledConfiguresNvidiaSpoofAndStepministratorArgv() {
		let plan = EndfieldLaunchEnvironment.plan(
			support: Self.support,
			baseEnvironment: ["WINEPREFIX": "/Prefix"],
			starterWindowsPath: "C:\\Program Files\\GRYPHLINK\\1.6.0\\Games.exe",
			server: .global,
			usesStepministrator: true,
			disabledPatches: [],
			usesMetalPerformanceHUD: true,
			debugLogging: false
		)

		#expect(plan.executableURL == Self.support.executableURL)
		#expect(
			plan.arguments == [
				"C:\\stepministrator\\stepministrator.exe",
				"C:\\Program Files\\GRYPHLINK\\1.6.0\\Games.exe",
				"G:\\Endfield.exe",
				"-launcher_lang=en-us",
				"-launcher_sub_channel=6",
			])
		#expect(plan.environment["VK_DRIVER_FILES"] == Self.support.vulkanICDURL.path)
		#expect(plan.environment["WINE_NGX_SIGNER"] == "1")
		#expect(plan.environment["DXMT_ENABLE_NVEXT"] == "1")
		#expect(plan.environment["LMISXH_AKMOCL_KK_GPU_VENDOR_ID"] == "10de")
		#expect(plan.environment["LMISXH_AKMOCL_KK_GPU_DEVICE_ID"] == "2684")
		#expect(plan.environment["LMISXH_AKMOCL_KK_GPU_NAME"] == "NVIDIA GeForce RTX 4090")
		#expect(plan.environment["LMISXH_AKMOCL_KK_GPU_DRIVER_VERSION"] == "581.15")
		#expect(plan.environment["WINEDLLOVERRIDES"] == EndfieldLaunchEnvironment.dlssOverrides)
		#expect(plan.environment["MTL_HUD_ENABLED"] == "1")
		#expect(plan.environment["LMISXH_AKMOCL_MENU"] == "1")
	}

	@Test
	func dlssPatchGateDisabledStripsSpoofAndFallsBackToPlainVulkan() {
		let plan = EndfieldLaunchEnvironment.plan(
			support: Self.support,
			baseEnvironment: [
				"WINEPREFIX": "/Prefix",
				"WINE_NGX_SIGNER": "1",
				"LMISXH_AKMOCL_KK_GPU_VENDOR_ID": "10de",
			],
			starterWindowsPath: "C:\\Program Files\\GRYPHLINK\\1.6.0\\Games.exe",
			server: .global,
			usesStepministrator: true,
			disabledPatches: [.kosmicKrispDLSS, .menu],
			usesMetalPerformanceHUD: false,
			debugLogging: true
		)

		#expect(plan.environment["WINE_NGX_SIGNER"] == nil)
		#expect(plan.environment["DXMT_ENABLE_NVEXT"] == nil)
		#expect(plan.environment["DXMT_CONFIG"] == nil)
		#expect(plan.environment["LMISXH_AKMOCL_KK_GPU_VENDOR_ID"] == nil)
		#expect(
			plan.environment["WINEDLLOVERRIDES"] == EndfieldLaunchEnvironment.plainVulkanOverrides)
		#expect(plan.environment["LMISXH_AKMOCL_MENU"] == "0")
		#expect(plan.environment["DXMT_LOG_LEVEL"] == "info")
		#expect(plan.environment["MTL_HUD_ENABLED"] == nil)
	}

	@Test
	func disablingStepministratorLaunchesEndfieldDirectlyWithServerArguments() {
		let plan = EndfieldLaunchEnvironment.plan(
			support: Self.support,
			baseEnvironment: ["WINEPREFIX": "/Prefix"],
			starterWindowsPath: nil,
			server: .china,
			usesStepministrator: false,
			disabledPatches: [],
			usesMetalPerformanceHUD: false,
			debugLogging: false
		)

		#expect(
			plan.arguments == [
				"G:\\Endfield.exe",
				"-launcher_lang=zh-cn",
				"-launcher_sub_channel=1",
			])
	}
}
