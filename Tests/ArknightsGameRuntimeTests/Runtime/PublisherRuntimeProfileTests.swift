// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Testing

@testable import ArknightsGameRuntime

private struct ProfileExpectation: Sendable {
	let region: GameRegion
	let registryEntryCount: Int
	let launchEnvironment: [String: String]
	let helperArguments: [String]?
}

private let bilibiliLocale = ["LANG": "zh_CN.UTF-8", "LC_ALL": "zh_CN.UTF-8"]

@Test(
	arguments: [
		ProfileExpectation(
			region: .global, registryEntryCount: 0, launchEnvironment: [:], helperArguments: nil),
		ProfileExpectation(
			region: .japan, registryEntryCount: 0, launchEnvironment: [:], helperArguments: nil),
		ProfileExpectation(
			region: .korea, registryEntryCount: 0, launchEnvironment: [:], helperArguments: nil),
		ProfileExpectation(
			region: .taiwan, registryEntryCount: 0, launchEnvironment: [:], helperArguments: nil),
		ProfileExpectation(
			region: .china, registryEntryCount: 0, launchEnvironment: [:], helperArguments: nil),
		ProfileExpectation(
			region: .chinaBilibili, registryEntryCount: 8, launchEnvironment: bilibiliLocale,
			helperArguments: ["G:\\BLPlatform64\\BilibiliWindowController.exe"]),
	]
)
private func eachServerGetsItsOwnRegistryEnvironmentAndHelper(_ expected: ProfileExpectation) {
	let profile = PublisherRuntimeProfile.profile(for: expected.region)

	#expect(profile.registryStep?.entries.count ?? 0 == expected.registryEntryCount)
	#expect(profile.launchEnvironment == expected.launchEnvironment)
	#expect(profile.helperProcess?.arguments == expected.helperArguments)
}

@Test
func theBilibiliProfileWritesTheExactFontFallbacks() throws {
	let step = try #require(PublisherRuntimeProfile.profile(for: .chinaBilibili).registryStep)
	let gdi = "HKLM\\Software\\Microsoft\\Windows NT\\CurrentVersion\\FontSubstitutes"
	let directWrite = "HKCU\\Software\\Wine\\Fonts\\Replacements"

	#expect(step.name == "bilibili-fonts")
	#expect(
		step.entries == [
			WineRegistryEntry(
				key: gdi, name: "Microsoft YaHei", kind: .string("Hiragino Sans GB W3")),
			WineRegistryEntry(
				key: gdi, name: "Microsoft YaHei UI", kind: .string("Hiragino Sans GB W3")),
			WineRegistryEntry(key: gdi, name: "SimSun", kind: .string("Hiragino Sans GB W3")),
			WineRegistryEntry(
				key: directWrite, name: "Microsoft YaHei", kind: .string("Hiragino Sans GB W3")),
			WineRegistryEntry(
				key: directWrite, name: "MicrosoftYaHei-Bold", kind: .string("Hiragino Sans GB W6")),
			WineRegistryEntry(
				key: directWrite, name: "PingFangSC-Regular", kind: .string("Hiragino Sans GB W3")),
			WineRegistryEntry(
				key: directWrite, name: "Noto Sans CJK SC", kind: .string("Hiragino Sans GB W3")),
			WineRegistryEntry(
				key: directWrite, name: "Noto Sans CJK JP", kind: .string("Hiragino Sans GB W3")),
		])
}
