// SPDX-License-Identifier: MPL-2.0

import Foundation

package struct PresetGallerySearchQuery: Equatable, Sendable {
	package let destination: PresetGalleryDestination
	package let searchText: String
	package let committedTags: [String]
	package let selectedCategory: WallpaperCategory?
	package let catalogRevision: Int
	package let avatarRevision: Int
	package let catalogReady: Bool

	package init(
		destination: PresetGalleryDestination, searchText: String, committedTags: [String],
		selectedCategory: WallpaperCategory?, catalogRevision: Int, avatarRevision: Int,
		catalogReady: Bool
	) {
		self.destination = destination
		self.searchText = searchText
		self.committedTags = committedTags
		self.selectedCategory = selectedCategory
		self.catalogRevision = catalogRevision
		self.avatarRevision = avatarRevision
		self.catalogReady = catalogReady
	}
}

package struct PresetGallerySearchResults: Equatable, Sendable {
	package let filteredAvatars: [PresetAvatar]
	package let filteredWallpapers: [PresetWallpaper]
	package let wallpaperCategoryCounts: [WallpaperCategory?: Int]
	package let wallpaperTerms: [String]
	package let operatorCounts: [OperatorArtCount]

	package static let empty = Self(
		filteredAvatars: [],
		filteredWallpapers: [],
		wallpaperCategoryCounts: [:],
		wallpaperTerms: [],
		operatorCounts: []
	)
}
