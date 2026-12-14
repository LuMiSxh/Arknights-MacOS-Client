// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
package final class CustomizationController {
	typealias DataLoader = @Sendable (URL) async throws -> Data
	typealias DataStager = @Sendable (Data, URL) async throws -> Void
	typealias IconCommitter = @Sendable (URL, URL) throws -> Void
	typealias IconPublicationPreparer =
		@Sendable ([URL], UUID, LauncherLog) async throws
		-> CustomizationImageIO.PreparedPublication
	typealias AccentExtractor = @MainActor @Sendable (NSImage) async -> ExtractedAccent?
	typealias DynamicIconRenderer = @MainActor (Double) -> NSImage?

	let lifecycle: LauncherLifecycleStore
	package let paths: AppPaths
	let preferences: LauncherPreferencesStore
	package let log: LauncherLog
	package let artworkCache: ArtworkCache
	package let launcherIconManager: LauncherIconManager
	package let region: @MainActor () -> GameRegion
	package let activeGame: @MainActor () -> Game
	package let usesDynamicTheme: @MainActor () -> Bool

	package private(set) var heroBackground: HeroBackground? {
		didSet {
			updateThemeColor()
			updateArtworkColorScheme()
		}
	}
	package var heroArtwork: NSImage? { heroBackground?.still }
	package var officialLogo: NSImage?
	package private(set) var hasCustomAppIcon = false
	package private(set) var hasCompletedInitialArtworkLoad = false
	package private(set) var hasCustomGameIcon = false
	// Flips once `restoreInitialArtwork(for:)` finishes, so the launcher window can stay
	// hidden until it has real wallpaper/logo to show instead of a placeholder.
	package var dynamicThemeHue: Double?
	package var accentColor: Color = LauncherVisuals.cyan
	// Tone that the artwork's bottom band calls for. Read it through `homeColorScheme(for:)`.
	var artworkColorScheme: ColorScheme = .dark

	package private(set) var activeThemeCacheKey: String?
	// Increments only when the persisted custom artwork changes. Branding refreshes use this
	// generation to reject an official image that was already in flight when the user chose a
	// custom image.
	package private(set) var customArtworkGeneration: UInt64 = 0
	package private(set) var hasPersistedCustomArtwork = false
	let dataLoader: DataLoader
	let dataStager: DataStager
	let iconCommitter: IconCommitter
	let iconPublicationPreparer: IconPublicationPreparer
	let accentExtractor: AccentExtractor
	let dynamicIconRenderer: DynamicIconRenderer
	let homeLuminanceCache: HomeLuminanceCache
	@ObservationIgnored var artworkOperationID: UUID?
	@ObservationIgnored let passiveArtworkLoad = TaskSlot()
	@ObservationIgnored var artworkMutationInFlight = false
	@ObservationIgnored var themeOperationID: UUID?
	@ObservationIgnored let homeSchemeSlot = TaskSlot()
	@ObservationIgnored var operatorIconOperationID: UUID?
	@ObservationIgnored let passiveIconRefresh = TaskSlot()
	@ObservationIgnored var iconMutationGeneration: UInt64 = 0
	@ObservationIgnored var iconMutationInFlight = false
	@ObservationIgnored let iconRestore = TaskSlot()
	@ObservationIgnored let officialLogoLoad = TaskSlot()

	func customArtworkDidChange() {
		customArtworkGeneration &+= 1
	}

	func setHasPersistedCustomArtwork(_ value: Bool) {
		hasPersistedCustomArtwork = value
	}

	func setHasCustomAppIcon(_ value: Bool) {
		hasCustomAppIcon = value
	}

	func setHasCustomGameIcon(_ value: Bool) {
		hasCustomGameIcon = value
	}

	package func markInitialArtworkLoadComplete() {
		hasCompletedInitialArtworkLoad = true
		// This flag is the only gate on the black startup cover in `ContentView`.
		StartupTimeline.shared.mark("presented")
	}

	package convenience init(
		lifecycle: LauncherLifecycleStore,
		paths: AppPaths,
		preferences: LauncherPreferencesStore,
		log: LauncherLog? = nil,
		artworkCache: ArtworkCache? = nil,
		launcherIconManager: LauncherIconManager,
		region: @escaping @MainActor () -> GameRegion,
		activeGame: @escaping @MainActor () -> Game,
		usesDynamicTheme: @escaping @MainActor () -> Bool
	) {
		self.init(
			lifecycle: lifecycle,
			paths: paths,
			preferences: preferences,
			log: log,
			artworkCache: artworkCache,
			launcherIconManager: launcherIconManager,
			region: region,
			activeGame: activeGame,
			usesDynamicTheme: usesDynamicTheme,
			dataLoader: nil
		)
	}

	// Designated initializer. Tests inject the I/O and rendering seams through it.
	init(
		lifecycle: LauncherLifecycleStore,
		paths: AppPaths,
		preferences: LauncherPreferencesStore,
		log: LauncherLog? = nil,
		artworkCache: ArtworkCache? = nil,
		launcherIconManager: LauncherIconManager,
		region: @escaping @MainActor () -> GameRegion,
		activeGame: @escaping @MainActor () -> Game,
		usesDynamicTheme: @escaping @MainActor () -> Bool,
		dataLoader: DataLoader? = nil,
		dataStager: DataStager? = nil,
		iconCommitter: IconCommitter? = nil,
		iconPublicationPreparer: IconPublicationPreparer? = nil,
		accentExtractor: AccentExtractor? = nil,
		dynamicIconRenderer: DynamicIconRenderer? = nil
	) {
		self.lifecycle = lifecycle
		self.paths = paths
		self.preferences = preferences
		self.log = log ?? lifecycle.log
		self.artworkCache = artworkCache ?? ArtworkCache(directory: paths.artworkCache)
		self.launcherIconManager = launcherIconManager
		self.region = region
		self.activeGame = activeGame
		self.usesDynamicTheme = usesDynamicTheme
		self.dataLoader = dataLoader ?? CustomizationImageIO.load
		self.dataStager = dataStager ?? CustomizationImageIO.stage
		self.iconCommitter = iconCommitter ?? CustomizationImageIO.commit
		self.iconPublicationPreparer =
			iconPublicationPreparer
			?? CustomizationImageIO.preparePublication
		self.accentExtractor = accentExtractor ?? WallpaperColorExtractor.extractAccent
		self.homeLuminanceCache = HomeLuminanceCache(
			preferences: preferences, measure: WallpaperColorExtractor.homeLuminance(from:))
		self.dynamicIconRenderer = dynamicIconRenderer ?? AppIconRenderer.tintedDefaultIcon
	}

	package static func officialThemeCacheKey(
		for region: GameRegion, artworkCacheKey: String
	)
		-> String
	{
		"official.\(region.rawValue).\(artworkCacheKey)"
	}

	package static func officialEndfieldThemeCacheKey(_ artworkCacheKey: String) -> String {
		"official.endfield.\(artworkCacheKey)"
	}

	package func applyEndfieldOfficialBackground(_ assets: ArtworkCache.EndfieldBackgroundAssets) {
		guard activeGame() == .endfield, !hasPersistedCustomArtwork,
			let poster = NSImage(data: assets.stillData)
		else { return }
		let background: HeroBackground =
			assets.videoURL.map { .video(url: $0, poster: poster) } ?? .image(poster)
		let key =
			Self.officialEndfieldThemeCacheKey(assets.cacheKey)
			+ (assets.videoURL != nil ? ".video" : "")
		setHeroBackground(background, themeCacheKey: key)
	}

	package func restoreEndfieldArtwork() async {
		let hasCustom = await loadCustomArtwork()
		// A switch back to Arknights during the load owns the hero now.
		guard activeGame() == .endfield else { return }
		if !hasCustom, !hasPersistedCustomArtwork, !artworkMutationInFlight {
			do {
				if let cached = try artworkCache.cachedEndfieldBackground() {
					applyEndfieldOfficialBackground(cached)
				} else {
					setHeroBackground(nil, themeCacheKey: nil)
				}
			} catch {
				log.warning(.customization, "endfield-cached-artwork-load-failed", error: error)
			}
		}
		officialLogoLoad.invalidate()
		officialLogo = nil
		do {
			if let data = try artworkCache.cachedEndfieldLogoData(),
				let image = NSImage(data: data),
				activeGame() == .endfield
			{
				officialLogo = image
			}
		} catch {
			log.warning(.customization, "endfield-cached-logo-load-failed", error: error)
		}
	}

	package func setHeroArtwork(_ image: NSImage?, themeCacheKey: String?) {
		setHeroBackground(image.map { HeroBackground.image($0) }, themeCacheKey: themeCacheKey)
	}

	@discardableResult
	func setHeroBackground(_ background: HeroBackground?, themeCacheKey: String?) -> Bool {
		guard heroBackground == nil || activeThemeCacheKey != themeCacheKey else { return false }
		activeThemeCacheKey = themeCacheKey
		heroBackground = background
		return true
	}
}
