// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsCustomization
import ArknightsDesignSystem
import SwiftUI

package struct PresetGalleryView: View {
	let catalog: PresetCatalogService
	let customization: CustomizationController
	let lifecycle: LauncherLifecycleStore
	let destination: PresetGalleryDestination
	@Environment(\.dismiss) private var dismiss
	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@Environment(\.launcherTheme) private var theme
	@State private var searchText = ""
	@State private var committedTags: [String] = []
	@State private var selectedCategory: WallpaperCategory?
	@State private var avatars: [PresetAvatar] = []
	@State private var wallpapers: [PresetWallpaper] = []
	@State private var searchResults = PresetGallerySearchResults.empty
	@State private var catalogRevision = 0
	@State private var avatarRevision = 0
	@State private var catalogRequestID = 0
	@State private var avatarRequestID = 0
	@State private var catalogReady = false
	@State private var isLoading = true
	@State private var applyingItemID: String?
	@State private var showsIconStylePreview = false
	package init(
		catalog: PresetCatalogService,
		customization: CustomizationController,
		lifecycle: LauncherLifecycleStore,
		destination: PresetGalleryDestination
	) {
		self.catalog = catalog
		self.customization = customization
		self.lifecycle = lifecycle
		self.destination = destination
	}
	package var body: some View {
		let hasSearchQuery = !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
		ZStack(alignment: .bottomTrailing) {
			VStack(spacing: 0) {
				PresetGalleryHeader(
					destination: destination,
					catalog: catalog,
					customization: customization,
					avatars: avatars,
					showsIconStylePreview: $showsIconStylePreview
				)
				Divider().overlay(theme.hairline)
				HStack(spacing: LauncherTokens.Spacing.control) {
					PresetGallerySearchBar(
						destination: destination,
						searchText: $searchText,
						committedTags: $committedTags
					)
					.frame(maxWidth: .infinity)
					if destination == .artwork {
						WallpaperCategoryFilter(
							selection: $selectedCategory,
							counts: searchResults.wallpaperCategoryCounts,
							operatorCounts: searchResults.operatorCounts,
							onSelectOperator: { tag in
								if !committedTags.contains(tag) { committedTags.append(tag) }
							}
						)
					}
				}
				.padding(.horizontal, LauncherTokens.Spacing.page)
				.padding(.vertical, LauncherTokens.Spacing.panel)
				PresetGallerySuggestions(
					destination: destination,
					avatars: hasSearchQuery ? searchResults.filteredAvatars : [],
					wallpaperTerms: hasSearchQuery ? searchResults.wallpaperTerms : []
				) { selection in
					searchText =
						destination == .artwork
						? PresetSearch.applyingSuggestion(selection, to: searchText)
						: selection
				}
				.padding(.horizontal, LauncherTokens.Spacing.page)
				ScrollView {
					Group {
						if isLoading {
							PresetGalleryLoadingView(text: destination.loadingText)
						} else if destination == .artwork {
							if searchResults.filteredWallpapers.isEmpty {
								PresetGalleryEmptyView(
									text: destination.emptyText, systemImage: "photo")
							} else {
								PresetWallpaperGrid(
									catalog: catalog,
									wallpapers: searchResults.filteredWallpapers,
									applyingItemID: applyingItemID,
									onSelect: applyWallpaper
								)
							}
						} else {
							if searchResults.filteredAvatars.isEmpty {
								PresetGalleryEmptyView(
									text: destination.emptyText, systemImage: "person.crop.square"
								)
							} else {
								PresetAvatarGrid(
									catalog: catalog,
									avatars: searchResults.filteredAvatars,
									applyingItemID: applyingItemID,
									onSelect: applyAvatar
								)
							}
						}
					}
					.padding(.horizontal, LauncherTokens.Spacing.page)
					.padding(.bottom, LauncherTokens.Spacing.galleryFooterInset)
				}
				.contentMargins(.top, LauncherTokens.Spacing.control, for: .scrollIndicators)
				.contentMargins(.bottom, LauncherTokens.Spacing.page, for: .scrollIndicators)
			}
			FloatingActionFooterFade(height: LauncherTokens.Layout.footerFadeHeight)
			FloatingActionBar {
				FloatingDoneButton {
					dismiss()
				}
			}
			.padding(.trailing, LauncherTokens.Spacing.page)
			.padding(.bottom, LauncherTokens.Spacing.panel)
		}
		.frame(
			width: LauncherTokens.Layout.modalWidth,
			height: LauncherTokens.Layout.presetGalleryModalHeight
		)
		// The sheet is key while it is open, so the presenting window's theme reads as inactive.
		// Resolving the theme here, in the sheet's own window, keeps the accent.
		.launcherTheme(accent: customization.accentColor)
		.background(
			ZStack {
				theme.modalTint
				theme.modalDim
			}
		)
		.animation(
			LauncherMotion.animation(.crossfade, reduceMotion: reduceMotion),
			value: customization.dynamicThemeHue
		)
		.onExitCommand(perform: dismiss.callAsFunction)
		.task(id: destination) {
			isLoading = true
			catalogReady = false
			searchResults = .empty
			catalogRequestID &+= 1
			let taskDestination = destination
			let requestID = catalogRequestID
			let requestedRevision = catalogRevision
			do {
				let fetchedWallpapers: [PresetWallpaper]
				let fetchedAvatars: [PresetAvatar]
				if destination == .artwork {
					fetchedWallpapers = await catalog.fetchWallpapers()
					fetchedAvatars = []
				} else {
					fetchedWallpapers = []
					fetchedAvatars = await catalog.fetchAvatars()
				}
				try Task.checkCancellation()
				guard
					taskDestination == destination,
					requestID == catalogRequestID,
					requestedRevision == catalogRevision
				else { return }

				if destination == .artwork {
					wallpapers = fetchedWallpapers
				} else {
					avatars = fetchedAvatars
				}
				catalogRevision &+= 1
				catalogReady = true
				guard destination == .operatorIcons else { return }
				await applyRefreshedAvatars(replacing: fetchedAvatars)
			} catch is CancellationError {
				return
			} catch {
				guard
					!Task.isCancelled,
					taskDestination == destination,
					requestID == catalogRequestID,
					requestedRevision == catalogRevision
				else { return }
				if destination == .artwork {
					wallpapers = []
				} else {
					avatars = []
				}
				catalogRevision &+= 1
				catalogReady = true
			}
		}
		// Fetched separately from the wallpapers above so the operator roster (needed only to
		// identify operators among wallpaper tags for the filter's submenu) never delays the
		// Artwork grid itself from appearing.
		.task(id: destination) {
			guard destination == .artwork else { return }
			let taskDestination = destination
			avatarRequestID &+= 1
			let requestID = avatarRequestID
			let requestedRevision = avatarRevision
			do {
				let fetchedAvatars = await catalog.fetchAvatars()
				try Task.checkCancellation()
				guard
					taskDestination == destination,
					requestID == avatarRequestID,
					requestedRevision == avatarRevision
				else { return }
				avatars = fetchedAvatars
				avatarRevision &+= 1
				await applyRefreshedAvatars(replacing: fetchedAvatars)
			} catch is CancellationError {
				return
			} catch {
				return
			}
		}
		.task(id: searchQuery) {
			let query = searchQuery
			guard query.catalogReady else { return }
			let sourceAvatars = avatars
			let sourceWallpapers = wallpapers
			do {
				let computed = try await PresetSearch.results(
					for: query.destination,
					searchText: query.searchText,
					committedTags: query.committedTags,
					selectedCategory: query.selectedCategory,
					avatars: sourceAvatars,
					wallpapers: sourceWallpapers
				)
				try Task.checkCancellation()
				guard
					PresetSearch.shouldPublishResults(
						request: query,
						currentQuery: searchQuery,
						isCancelled: Task.isCancelled
					)
				else { return }
				searchResults = computed
				isLoading = false
			} catch is CancellationError {
				return
			} catch {
				guard
					PresetSearch.shouldPublishResults(
						request: query,
						currentQuery: searchQuery,
						isCancelled: Task.isCancelled
					)
				else { return }
				searchResults = .empty
				isLoading = false
				lifecycle.show(error, context: "Preset gallery search")
			}
		}
	}

	private var searchQuery: PresetGallerySearchQuery {
		PresetGallerySearchQuery(
			destination: destination,
			searchText: searchText,
			committedTags: committedTags,
			selectedCategory: selectedCategory,
			catalogRevision: catalogRevision,
			avatarRevision: avatarRevision,
			catalogReady: catalogReady
		)
	}
	// Swaps in the refreshed operator catalog once its background update finishes, so renamed
	// or newly added operators appear without reopening the gallery.
	private func applyRefreshedAvatars(replacing shown: [PresetAvatar]) async {
		let expected = destination
		guard let refreshed = await catalog.refreshedAvatars(replacing: shown),
			!Task.isCancelled, destination == expected, avatars == shown
		else { return }
		avatars = refreshed
		if expected == .artwork {
			avatarRevision &+= 1
		} else {
			catalogRevision &+= 1
		}
	}

	private func applyAvatar(_ avatar: PresetAvatar) {
		applyPreset(id: avatar.id, url: avatar.url) { data in
			await customization.applyPresetAvatar(data: data)
		}
	}
	private func applyWallpaper(_ wp: PresetWallpaper) {
		applyPreset(id: wp.id, url: wp.url) { data in
			await customization.applyDirectCustomArtwork(data: data)
		}
	}

	private func applyPreset(
		id: String,
		url: URL,
		apply: @escaping @MainActor (Data) async -> Void
	) {
		guard applyingItemID == nil else { return }
		applyingItemID = id
		let taskDestination = destination
		Task {
			do {
				let data = try await catalog.imageData(
					for: url, cacheKey: id, priority: .interactive)
				guard isCurrentApplication(id: id, destination: taskDestination) else { return }
				await apply(data)
				guard isCurrentApplication(id: id, destination: taskDestination) else { return }
				dismiss()
			} catch {
				guard isCurrentApplication(id: id, destination: taskDestination) else { return }
				applyingItemID = nil
				lifecycle.show(error)
			}
		}
	}

	private func isCurrentApplication(
		id: String, destination expected: PresetGalleryDestination
	)
		-> Bool
	{
		!Task.isCancelled && destination == expected && applyingItemID == id
	}
}
