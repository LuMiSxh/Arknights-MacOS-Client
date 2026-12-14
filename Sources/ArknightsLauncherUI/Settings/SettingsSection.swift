// SPDX-License-Identifier: MPL-2.0

import ArknightsCore

/// Sidebar group. The caption labels the group in the settings rail.
enum SettingsGroup: CaseIterable {
	case game
	case launcher
	case support

	func caption(for activeGame: Game) -> String {
		switch self {
		case .game:
			switch activeGame {
			case .arknights: "Arknights"
			case .endfield: "Endfield"
			}
		case .launcher: "Launcher"
		case .support: "Support"
		}
	}
}

/// Pages that belong to the launcher shell, whichever game is active.
enum ShellSettingsSection {
	case runtime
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
		case .appearance, .integration, .updates: .launcher
		case .help, .about: .support
		#if DEBUG
			case .developer: .support
		#endif
		}
	}

	var title: String {
		switch self {
		case .runtime: "Runtime"
		case .appearance: "Appearance"
		case .integration: "Integration"
		case .updates: "Updates"
		case .help: "Help"
		case .about: "About"
		#if DEBUG
			case .developer: "Developer"
		#endif
		}
	}

	var systemImage: String {
		switch self {
		case .runtime: "cpu"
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
enum ArknightsSettingsSection {
	case game
	case servers
	case storage
	case statistics

	var title: String {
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

/// Pages that only exist while Endfield is the active game.
enum EndfieldSettingsSection {
	case game
	case installation
	case storage
	case statistics

	var title: String {
		switch self {
		case .game: "Game"
		case .installation: "Installation"
		case .storage: "Storage"
		case .statistics: "Playtime"
		}
	}

	var systemImage: String {
		switch self {
		case .game: "gamecontroller"
		case .installation: "globe"
		case .storage: "internaldrive"
		case .statistics: "chart.bar.xaxis"
		}
	}
}

/// A page in the settings rail. A game section carries its game's type, so it cannot appear for
/// another game. Selection is view state only and is never persisted.
enum SettingsSection: Hashable, Identifiable {
	case shell(ShellSettingsSection)
	case arknights(ArknightsSettingsSection)
	case endfield(EndfieldSettingsSection)

	static let initial = SettingsSection.arknights(.game)

	static func initial(for game: Game) -> SettingsSection {
		switch game {
		case .arknights: .arknights(.game)
		case .endfield: .endfield(.game)
		}
	}

	/// The rail in display order: the active game's pages first, with the shared Runtime page
	/// among them, then the launcher and support pages.
	static func rail(for game: Game, isDeveloperMode: Bool) -> [SettingsSection] {
		let gamePages: [SettingsSection] =
			switch game {
			case .arknights:
				[
					.arknights(.game), .arknights(.servers), .shell(.runtime),
					.arknights(.storage), .arknights(.statistics),
				]
			case .endfield:
				[
					.endfield(.game), .endfield(.installation), .shell(.runtime),
					.endfield(.storage), .endfield(.statistics),
				]
			}
		let shellPages: [SettingsSection] = [
			.shell(.appearance), .shell(.integration), .shell(.updates), .shell(.help),
			.shell(.about),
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
		case .arknights, .endfield: .game
		}
	}

	var title: String {
		switch self {
		case .shell(let section): section.title
		case .arknights(let section): section.title
		case .endfield(let section): section.title
		}
	}

	var systemImage: String {
		switch self {
		case .shell(let section): section.systemImage
		case .arknights(let section): section.systemImage
		case .endfield(let section): section.systemImage
		}
	}
}
