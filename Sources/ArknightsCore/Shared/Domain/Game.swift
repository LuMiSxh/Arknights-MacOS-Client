// SPDX-License-Identifier: MPL-2.0

/// A game the launcher manages. `GameRegion` lists the Arknights servers; `EndfieldServer`
/// lists the Endfield ones.
package enum Game: String, CaseIterable, Codable, Sendable {
	case arknights
	case endfield
}

/// The Arknights: Endfield servers. Global is the only one.
package enum EndfieldServer: String, CaseIterable, Codable, Sendable, Identifiable {
	case global

	package var id: String { rawValue }

	package var publisher: GamePublisher { .gryphline }

	/// The stable folder name for this server under `Games`. It never changes after release.
	package var serverIdentifier: String { "endfield-\(rawValue)" }
}
