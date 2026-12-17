// SPDX-License-Identifier: MPL-2.0

import Foundation

/// A place inside the launcher that an announcement button can open. The popup handles these
/// links in-process; the app does not register the scheme with the system.
///
/// Format: exactly `arknights-client://settings/<page>`, with no other URL parts.
/// The page ids are stable and independent of display titles. `scripts/manage_announcements.py`
/// repeats this list (`SETTINGS_PAGES`); change both together.
nonisolated enum LauncherLink: Equatable {
	case settings(SettingsSection)

	static let scheme = "arknights-client"

	private static let settingsPages: [String: SettingsSection] = [
		"game": .arknights(.game),
		"installation": .arknights(.servers),
		"storage": .arknights(.storage),
		"playtime": .arknights(.statistics),
		"runtime": .shell(.runtime),
		"general": .shell(.general),
		"appearance": .shell(.appearance),
		"integration": .shell(.integration),
		"updates": .shell(.updates),
		"help": .shell(.help),
		"about": .shell(.about),
	]

	init?(url: URL) {
		let prefix = "\(Self.scheme)://settings/"
		let text = url.absoluteString
		guard text.hasPrefix(prefix),
			let section = Self.settingsPages[String(text.dropFirst(prefix.count))]
		else { return nil }
		self = .settings(section)
	}
}
