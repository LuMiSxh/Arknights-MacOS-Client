// SPDX-License-Identifier: MPL-2.0

import Foundation

/// A game the launcher manages. `GameRegion` lists the Arknights servers; `EndfieldServer`
/// lists the Endfield ones.
package enum Game: String, CaseIterable, Codable, Sendable {
	case arknights
	case endfield
}

/// The Arknights: Endfield distribution servers.
package enum EndfieldServer: String, CaseIterable, Codable, Sendable, Identifiable {
	case global
	case china
	case chinaBilibili

	package var id: String { rawValue }

	package var displayName: String {
		switch self {
		case .global: "Global"
		case .china: "China"
		case .chinaBilibili: "China (Bilibili)"
		}
	}

	package var publisher: GamePublisher {
		switch self {
		case .global: .gryphline
		case .china, .chinaBilibili: .hypergryph
		}
	}

	package var publisherName: String {
		switch self {
		case .global: "Gryphline"
		case .china, .chinaBilibili: "Hypergryph"
		}
	}

	package var languageArgument: String {
		switch self {
		case .global: "en-us"
		case .china, .chinaBilibili: "zh-cn"
		}
	}

	package var subChannelArgument: String {
		switch self {
		case .global: "6"
		case .china: "1"
		case .chinaBilibili: "2"
		}
	}

	/// The stable folder name for this server under `Games`. It never changes after release.
	package var serverIdentifier: String { "endfield-\(rawValue)" }
}

/// A game server that playtime statistics can bucket sessions by.
package protocol PlaytimeServer:
	RawRepresentable, Hashable, Codable, Sendable, Identifiable
where RawValue == String {
	var displayName: String { get }
}

extension GameRegion: PlaytimeServer {}
extension EndfieldServer: PlaytimeServer {}

/// Daily reset timezones for Arknights: Endfield. All servers reset at 04:00 local server time.
package enum EndfieldResetZone:
	String, CaseIterable, Codable, Sendable, Identifiable, DailyResetSource
{
	case americasEurope
	case asia
	case china

	package var id: String { rawValue }

	package var displayName: String {
		switch self {
		case .americasEurope: "Americas / Europe (UTC−5)"
		case .asia: "Asia (UTC+8)"
		case .china: "China (UTC+8)"
		}
	}

	package var serverTimeZone: TimeZone {
		let hoursFromUTC =
			switch self {
			case .americasEurope: -5
			case .asia, .china: 8
			}
		return TimeZone(secondsFromGMT: hoursFromUTC * 3600) ?? .gmt
	}
}
