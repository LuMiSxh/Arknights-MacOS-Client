// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

/// Sidebar group. The caption labels the group in the settings rail.
enum SettingsGroup: CaseIterable {
	case game
	case launcher
	case support

	var caption: LocalizedStringResource {
		switch self {
		case .game: "Arknights"
		case .launcher: "Launcher"
		case .support: "Support"
		}
	}
}

/// Pages that belong to the launcher shell, whichever game is active.
nonisolated enum ShellSettingsSection {
	case runtime
	case general
	case appearance
	case integration
	case updates
	case help
	case about
	#if DEBUG
		case developer
	#endif

	var group: SettingsGroup {
		switch self {
		case .runtime: .game
		case .general, .appearance, .integration, .updates: .launcher
		case .help, .about: .support
		#if DEBUG
			case .developer: .support
		#endif
		}
	}

	var title: LocalizedStringResource {
		switch self {
		case .runtime: "Runtime"
		case .general: "General"
		case .appearance: "Appearance"
		case .integration: "Integration"
		case .updates: "Updates"
		case .help: "Help"
		case .about: "About"
		#if DEBUG
			case .developer: .developmentOnly("Developer")
		#endif
		}
	}

	var systemImage: String {
		switch self {
		case .runtime: "cpu"
		case .general: "gearshape"
		case .appearance: "paintbrush"
		case .integration: "puzzlepiece.extension"
		case .updates: "arrow.trianglehead.2.clockwise"
		case .help: "lifepreserver"
		case .about: "info.circle"
		#if DEBUG
			case .developer: "hammer"
		#endif
		}
	}
}

/// Pages that only exist while Arknights is the active game.
nonisolated enum ArknightsSettingsSection {
	case game
	case servers
	case storage
	case statistics

	var title: LocalizedStringResource {
		switch self {
		case .game: "Game"
		case .servers: "Installation"
		case .storage: "Storage"
		case .statistics: "Playtime"
		}
	}

	var systemImage: String {
		switch self {
		case .game: "gamecontroller"
		case .servers: "globe"
		case .storage: "internaldrive"
		case .statistics: "chart.bar.xaxis"
		}
	}
}

/// A page in the settings rail. A game section carries its game's type, so it cannot appear for
/// another game. Selection is view state only and is never persisted.
nonisolated enum SettingsSection: Hashable, Identifiable {
	case shell(ShellSettingsSection)
	case arknights(ArknightsSettingsSection)

	static let initial = SettingsSection.arknights(.game)

	/// The rail in display order: the game pages first, with the shared Runtime page among them,
	/// then the launcher and support pages.
	static func rail(isDeveloperMode: Bool) -> [SettingsSection] {
		let gamePages: [SettingsSection] = [
			.arknights(.game), .arknights(.servers), .shell(.runtime),
			.arknights(.storage), .arknights(.statistics),
		]
		let shellPages: [SettingsSection] = [
			.shell(.general), .shell(.appearance), .shell(.integration), .shell(.updates),
			.shell(.help), .shell(.about),
		]
		#if DEBUG
			return gamePages + shellPages + (isDeveloperMode ? [.shell(.developer)] : [])
		#else
			return gamePages + shellPages
		#endif
	}

	var id: Self { self }

	var group: SettingsGroup {
		switch self {
		case .shell(let section): section.group
		case .arknights: .game
		}
	}

	var title: LocalizedStringResource {
		switch self {
		case .shell(let section): section.title
		case .arknights(let section): section.title
		}
	}

	var systemImage: String {
		switch self {
		case .shell(let section): section.systemImage
		case .arknights(let section): section.systemImage
		}
	}
}
