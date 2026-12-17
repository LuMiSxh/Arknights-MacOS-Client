// SPDX-License-Identifier: MPL-2.0

import Foundation

/// A place inside the launcher that an announcement button can open. The popup handles these
/// links in-process; the app does not register the scheme with the system.
///
/// Format: `arknights-client://settings` or `arknights-client://settings/<page>`.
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
		guard url.scheme?.lowercased() == Self.scheme, url.host() == "settings",
			url.query() == nil, url.fragment() == nil
		else { return nil }
		let pages = url.pathComponents.filter { $0 != "/" }
		switch pages.count {
		case 0: self = .settings(.initial)
		case 1:
			guard let section = Self.settingsPages[pages[0]] else { return nil }
			self = .settings(section)
		default: return nil
		}
	}
}
