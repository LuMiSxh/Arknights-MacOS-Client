// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import Foundation
import Observation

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
	typealias DynamicIconRenderer = @Sendable (Double) async -> RenderedIcon?

	let lifecycle: LauncherLifecycleStore
	package let paths: AppPaths
	let preferences: LauncherPreferencesStore
	package let log: LauncherLog
	package let artworkCache: ArtworkCache
	package let launcherIconManager: LauncherIconManager
	package let region: @MainActor () -> GameRegion
	package let usesDynamicTheme: @MainActor () -> Bool

	package private(set) var heroBackground: HeroBackground? {
		didSet {
			updateThemeColor()
			updateArtworkTone()
		}
	}
	package var heroArtwork: NSImage? { heroBackground?.still }
	/// Shown while no hero background is set, and decoded only then.
	@ObservationIgnored package private(set) lazy var fallbackArtwork =
		AppIconRenderer.bundledImage(.fallbackArtwork, log: log)
	package let officialLogo: OfficialLogoStore
	package private(set) var hasCustomAppIcon = false
	package private(set) var hasCompletedInitialArtworkLoad = false
	private var hasArtworkOnScreen = false
	package private(set) var hasCustomGameIcon = false
	// Flips once `restoreInitialArtwork(for:)` finishes, so the launcher window can stay
	// hidden until it has real wallpaper/logo to show instead of a placeholder.
	package var dynamicThemeHue: Double?
	// Nil means no artwork accent exists, so the UI uses its fallback accent.
	package internal(set) var accent: ExtractedAccent?
	// Tone that the artwork's bottom band calls for.
	package internal(set) var artworkTone: HomeTone = .dark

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
	/// `CFBundleVersion`; a new build re-persists the Dynamic Theme bundle icon.
	let appBuild: String?
	let homeLuminanceCache: HomeLuminanceCache
	@ObservationIgnored var artworkOperationID: UUID?
	@ObservationIgnored let passiveArtworkLoad = TaskSlot()
	@ObservationIgnored var artworkMutationInFlight = false
	@ObservationIgnored var themeOperationID: UUID?
	@ObservationIgnored let homeSchemeSlot = TaskSlot()
	@ObservationIgnored let dynamicIconSlot = TaskSlot()
	@ObservationIgnored var operatorIconOperationID: UUID?
	@ObservationIgnored let passiveIconRefresh = TaskSlot()
	@ObservationIgnored var iconMutationInFlight = false
	@ObservationIgnored let iconRestore = TaskSlot()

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
		StartupTimeline.shared.mark("presented")
	}

	/// The view prepares the first artwork off the main actor, so it is there a little later than
	/// the load completes.
	package func markArtworkOnScreen() {
		guard !hasArtworkOnScreen else { return }
		hasArtworkOnScreen = true
	}

	/// Whether the black startup cover in `ContentView` hides Home.
	package var isInitialArtworkPending: Bool {
		guard hasCompletedInitialArtworkLoad else { return true }
		return !hasArtworkOnScreen && (heroArtwork ?? fallbackArtwork) != nil
	}

	package convenience init(
		lifecycle: LauncherLifecycleStore,
		paths: AppPaths,
		preferences: LauncherPreferencesStore,
		log: LauncherLog? = nil,
		artworkCache: ArtworkCache? = nil,
		launcherIconManager: LauncherIconManager,
		region: @escaping @MainActor () -> GameRegion,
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
			usesDynamicTheme: usesDynamicTheme,
			appBuild: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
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
		usesDynamicTheme: @escaping @MainActor () -> Bool,
		appBuild: String? = nil,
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
		let artworkCache = artworkCache ?? ArtworkCache(directory: paths.artworkCache)
		self.artworkCache = artworkCache
		self.officialLogo = OfficialLogoStore(
			loader: { region in
				guard let data = try await artworkCache.officialLogoData(for: region),
					let logo = await CustomizationImageIO.decodeImage(data)
				else { throw LauncherError.invalidResponse }
				return logo
			}, log: self.log)
		self.launcherIconManager = launcherIconManager
		self.region = region
		self.usesDynamicTheme = usesDynamicTheme
		self.appBuild = appBuild
		self.dataLoader = dataLoader ?? CustomizationImageIO.load
		self.dataStager = dataStager ?? CustomizationImageIO.stage
		self.iconCommitter = iconCommitter ?? CustomizationImageIO.commit
		self.iconPublicationPreparer =
			iconPublicationPreparer
			?? CustomizationImageIO.preparePublication
		self.accentExtractor = accentExtractor ?? WallpaperColorExtractor.extractAccent
		self.homeLuminanceCache = HomeLuminanceCache(
			preferences: preferences, measure: WallpaperColorExtractor.homeLuminance(from:))
		let iconLog = self.log
		self.dynamicIconRenderer =
			dynamicIconRenderer
			?? { await AppIconRenderer.tintedDefaultIcon(for: $0, log: iconLog) }
	}

	package static func officialThemeCacheKey(
		for region: GameRegion, artworkCacheKey: String
	)
		-> String
	{
		"official.\(region.rawValue).\(artworkCacheKey)"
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
