// SPDX-License-Identifier: MPL-2.0

import Foundation
import Testing

@testable import ArknightsCustomization

@Suite("WallpaperSearch matching")
struct WallpaperSearchTests {

	@Test(
		"avatar search forgives one typo anywhere in a name",
		arguments: [
			("angelena", ["Angelina"]),
			("angelna", ["Angelina"]),
			("angellina", ["Angelina"]),
			("angalena", []),
			("guord", ["Amiya the Guard"]),
			("gu", ["Amiya the Guard"]),
			("gx", []),
		]
	)
	func avatarSearchForgivesOneTypo(query: String, expected: [String]) async throws {
		let avatars = ["Angelina", "Amiya the Guard"].map {
			PresetAvatar(id: "0", name: $0, filename: "", rarity: nil)
		}

		let matches = try await PresetSearch.avatars(matching: query, in: avatars)

		#expect(matches.map(\.name) == expected)
	}

	@Test("gallery result publication rejects stale and cancelled requests")
	func galleryResultsPublishOnlyForTheCurrentRequest() {
		let current = PresetGallerySearchQuery(
			destination: .artwork,
			searchText: "amiya",
			committedTags: [],
			selectedCategory: nil,
			catalogRevision: 2,
			avatarRevision: 1,
			catalogReady: true
		)
		let stale = PresetGallerySearchQuery(
			destination: current.destination,
			searchText: "ami",
			committedTags: [],
			selectedCategory: nil,
			catalogRevision: current.catalogRevision,
			avatarRevision: current.avatarRevision,
			catalogReady: true
		)
		let loading = PresetGallerySearchQuery(
			destination: current.destination,
			searchText: current.searchText,
			committedTags: current.committedTags,
			selectedCategory: current.selectedCategory,
			catalogRevision: current.catalogRevision,
			avatarRevision: current.avatarRevision,
			catalogReady: false
		)

		#expect(
			PresetSearch.shouldPublishResults(
				request: current, currentQuery: current, isCancelled: false
			)
		)
		#expect(
			!PresetSearch.shouldPublishResults(
				request: stale, currentQuery: current, isCancelled: false
			)
		)
		#expect(
			!PresetSearch.shouldPublishResults(
				request: current, currentQuery: current, isCancelled: true
			)
		)
		#expect(
			!PresetSearch.shouldPublishResults(
				request: loading, currentQuery: loading, isCancelled: false
			)
		)
	}
}
