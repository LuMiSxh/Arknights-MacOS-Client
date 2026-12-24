// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameInstallation

/// What one server's client needs from the runtime beyond the common launch: prefix registry,
/// environment, a helper process, and the compatibility gates. `profile(for:)` is the only place
/// that switches on the server; `WineRuntime` runs these steps without knowing which server it is.
struct PublisherRuntimeProfile: Equatable {
	/// Registry entries written into the prefix on every launch, after the prefix is prepared.
	struct RegistryStep: Equatable {
		/// Names the step in the runtime log when it fails.
		let name: String
		let description: String
		let completionNote: String
		let entries: [WineRegistryEntry]
	}

	/// A second Wine process started beside the game.
	struct HelperProcess: Equatable {
		let arguments: [String]
		let removedEnvironmentKeys: [String]
		let environmentOverrides: [String: String]

		func environment(from gameEnvironment: [String: String]) -> [String: String] {
			var environment = gameEnvironment
			for key in removedEnvironmentKeys { environment.removeValue(forKey: key) }
			return environment.merging(environmentOverrides) { _, override in override }
		}
	}

	let registryStep: RegistryStep?
	/// Added to the prefix environment before the prefix is prepared.
	let launchEnvironment: [String: String]
	/// The compatibility gates the runtime build reads, sent with every launch.
	let patchEnvironment: [String: String]
	let helperProcess: HelperProcess?

	static let standard = PublisherRuntimeProfile(
		registryStep: nil, launchEnvironment: [:],
		patchEnvironment: patchEnvironment(embeddedLoginWindow: false), helperProcess: nil)

	/// The publisher SDK logs worth collecting from the prefix. The upstream spelling is kept.
	static let sdkLogFileNames = [
		"u8sdk_pc.log",
		"u8core_ui_pc.log",
		"u8sdk_bilibili_pc.log",
		"platfrom_process.log",
		"HGWebview.log",
	]

	static func profile(for region: GameRegion) -> PublisherRuntimeProfile {
		let patchEnvironment = patchEnvironment(embeddedLoginWindow: region.usesEmbeddedLoginWindow)
		switch region.clientVariant {
		case .standard:
			return PublisherRuntimeProfile(
				registryStep: nil, launchEnvironment: [:], patchEnvironment: patchEnvironment,
				helperProcess: nil)
		case .bilibili:
			return PublisherRuntimeProfile(
				registryStep: RegistryStep(
					name: "bilibili-fonts",
					description: "Chinese font fallbacks",
					completionNote: "configured Bilibili Chinese font fallbacks.",
					entries: bilibiliFontEntries),
				launchEnvironment: ["LANG": "zh_CN.UTF-8", "LC_ALL": "zh_CN.UTF-8"],
				patchEnvironment: patchEnvironment,
				helperProcess: HelperProcess(
					arguments: [
						"G:\\BLPlatform64\\\(BilibiliPlatformCompatibility.controllerName)"
					],
					removedEnvironmentKeys: [
						"DYLD_INSERT_LIBRARIES",
						AppConstants.Runtime.gameIconPathEnvironmentKey,
						AppConstants.Runtime.launcherProcessIdentifierEnvironmentKey,
					],
					// The controller is a helper window, so it never uses the game's cursor or MetalFX path.
					environmentOverrides: [
						AppConstants.Runtime.hardwareCursorEnvironmentKey: "0",
						AppConstants.Runtime.metalFXSpatialUpscalingEnvironmentKey: "0",
					]))
		}
	}

	private static func patchEnvironment(embeddedLoginWindow: Bool) -> [String: String] {
		let value = embeddedLoginWindow ? "1" : "0"
		return [
			AppConstants.Runtime.cefCompatEnvironmentKey: value,
			AppConstants.Runtime.cnCompatEnvironmentKey: value,
		]
	}

	private static let bilibiliFontEntries: [WineRegistryEntry] = {
		let gdiKey = "HKLM\\Software\\Microsoft\\Windows NT\\CurrentVersion\\FontSubstitutes"
		let directWriteKey = "HKCU\\Software\\Wine\\Fonts\\Replacements"
		let gdiSubstitutions = ["Microsoft YaHei", "Microsoft YaHei UI", "SimSun"].map {
			WineRegistryEntry(key: gdiKey, name: $0, kind: .string("Hiragino Sans GB W3"))
		}
		let directWriteReplacements = [
			("Microsoft YaHei", "Hiragino Sans GB W3"),
			("MicrosoftYaHei-Bold", "Hiragino Sans GB W6"),
			("PingFangSC-Regular", "Hiragino Sans GB W3"),
			("Noto Sans CJK SC", "Hiragino Sans GB W3"),
			("Noto Sans CJK JP", "Hiragino Sans GB W3"),
		].map { name, replacement in
			WineRegistryEntry(key: directWriteKey, name: name, kind: .string(replacement))
		}
		return gdiSubstitutions + directWriteReplacements
	}()
}
