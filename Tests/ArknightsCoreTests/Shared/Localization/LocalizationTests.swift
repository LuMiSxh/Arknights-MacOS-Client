// SPDX-License-Identifier: MPL-2.0

import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsCore

@MainActor
@Test
func appLanguageControllerPersistsAppleLanguagesAndTracksRelaunch() {
	let suiteName = "com.lumisxh.arknights-client.l10n.\(UUID().uuidString)"
	guard let defaults = UserDefaults(suiteName: suiteName) else {
		fatalError("Failed to create isolated UserDefaults suite")
	}
	defaults.removePersistentDomain(forName: suiteName)
	defer { defaults.removePersistentDomain(forName: suiteName) }

	let controller = AppLanguageController(defaults: defaults, domainName: suiteName)
	#expect(controller.launchSelection == .system)
	#expect(controller.selectedOption == .system)
	#expect(!controller.requiresRelaunch)

	controller.select(.language(code: "zh-Hans"))
	#expect(controller.selectedOption == .language(code: "zh-Hans"))
	#expect(
		defaults.persistentDomain(forName: suiteName)?[AppLanguageController.appleLanguagesKey]
			as? [String] == ["zh-Hans"]
	)
	#expect(controller.requiresRelaunch)

	controller.select(.system)
	#expect(controller.selectedOption == .system)
	#expect(
		defaults.persistentDomain(forName: suiteName)?[AppLanguageController.appleLanguagesKey]
			== nil
	)
	#expect(!controller.requiresRelaunch)
}

@Test
func languageFallbackChainAndAutonymsCoverBCP47Tags() {
	#expect(AppLanguageOption.autonym(for: "en") == "English")
	#expect(AppLanguageOption.autonym(for: "zh-Hans") == "简体中文")
	#expect(AppLanguageOption.autonym(for: "ja") == "日本語")
	#expect(AppLanguageOption.autonym(for: "ko") == "한국어")

	#expect(
		LauncherLocalization.languageFallbackChain(for: "zh-Hans-CN")
			== ["zh-Hans-CN", "zh-Hans", "zh"]
	)
	#expect(LauncherLocalization.languageFallbackChain(for: "en_US") == ["en-US", "en"])
}

@Test
func supportArticlesResolveLocalizedMarkdownAndFallBackToEnglish() throws {
	let temporary = try TemporaryDirectory("SupportArticlesLocalization")
	defer { temporary.remove() }

	let bundleURL = temporary.url.appending(path: "Mock.bundle", directoryHint: .isDirectory)
	let resources = bundleURL.appending(path: "Contents/Resources", directoryHint: .isDirectory)
	let supportDir = resources.appending(path: "SupportArticles", directoryHint: .isDirectory)
	let zhDir = supportDir.appending(path: "zh-Hans", directoryHint: .isDirectory)
	try FileManager.default.createDirectory(at: zhDir, withIntermediateDirectories: true)

	let plistURL = bundleURL.appending(path: "Contents/Info.plist")
	try FileManager.default.createDirectory(
		at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true
	)
	let plist = """
		<?xml version="1.0" encoding="UTF-8"?>
		<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
		<plist version="1.0"><dict>
		<key>CFBundleIdentifier</key><string>com.example.mock</string>
		</dict></plist>
		"""
	try Data(plist.utf8).write(to: plistURL)

	// English articles for SV-ERR and NW-OFF; zh-Hans article only for SV-ERR.
	try Data("Intro\n\n<!-- recovery-start -->\n## What you can do\n\n1. English step.\n".utf8)
		.write(to: supportDir.appending(path: "sv-err.md"))
	try Data("Intro\n\n<!-- recovery-start -->\n## What you can do\n\n1. Check network.\n".utf8)
		.write(to: supportDir.appending(path: "nw-off.md"))
	try Data("<!-- recovery-start -->\n## 解决方法\n\n1. 检查网络。\n".utf8)
		.write(to: zhDir.appending(path: "sv-err.md"))

	guard let mockBundle = Bundle(url: bundleURL) else {
		Issue.record("Failed to open mock bundle at \(bundleURL.path)")
		return
	}

	let localized = SupportCode.serviceError.bundledTroubleshootingMarkdown(
		bundle: mockBundle,
		preferredLanguages: ["zh-Hans-CN", "en"]
	)
	#expect(localized?.contains("## 解决方法") == true)
	#expect(localized?.contains("1. 检查网络。") == true)

	// Missing zh-Hans article falls back cleanly to English.
	let fallback = SupportCode.networkUnavailable.bundledTroubleshootingMarkdown(
		bundle: mockBundle,
		preferredLanguages: ["zh-Hans-CN", "en"]
	)
	#expect(fallback?.contains("1. Check network.") == true)
}
