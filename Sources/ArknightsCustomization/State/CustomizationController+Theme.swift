// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import SwiftUI

extension CustomizationController {
	// Keeps Dynamic Theme state aligned with the current artwork and the region supplied by the
	// caller, while rejecting a delayed extraction for artwork that is no longer visible.
	package func updateThemeColor() {
		let themeOperationID = UUID()
		self.themeOperationID = themeOperationID
		guard usesDynamicTheme(), let heroArtwork else {
			dynamicThemeHue = nil
			accentColor = LauncherVisuals.cyan
			updateDynamicAppIcon(hue: nil)
			_ = startOperatorPresetIconRefresh(hue: nil)
			StartupTimeline.shared.mark("theme colors applied")
			return
		}
		let themeCacheKey = activeThemeCacheKey
		let artworkRegion = region()
		let cachedAccent =
			themeCacheKey
			.flatMap { preferences.dynamicThemeAccent(for: $0) }
			.map {
				ExtractedAccent(
					hue: $0.hue,
					saturation: $0.saturation,
					brightness: $0.brightness
				)
			}
		if let cachedAccent {
			applyThemeAccent(cachedAccent)
			updateDynamicAppIcon(hue: cachedAccent.hue)
			_ = startOperatorPresetIconRefresh(hue: cachedAccent.hue)
			StartupTimeline.shared.mark("theme colors applied")
			return
		}

		let accentExtractor = self.accentExtractor
		Task { [weak self] in
			guard let self else { return }
			let extracted = await accentExtractor(heroArtwork)
			guard self.themeOperationID == themeOperationID,
				self.heroArtwork === heroArtwork,
				self.activeThemeCacheKey == themeCacheKey,
				self.region() == artworkRegion
			else { return }
			if let themeCacheKey, let extracted {
				self.preferences.setDynamicThemeAccent(
					ThemeAccentSnapshot(
						hue: extracted.hue,
						saturation: extracted.saturation,
						brightness: extracted.brightness
					),
					for: themeCacheKey
				)
			}
			let resolvedAccent = extracted ?? cachedAccent
			self.applyThemeAccent(resolvedAccent)
			self.updateDynamicAppIcon(hue: resolvedAccent?.hue)
			await self.startOperatorPresetIconRefresh(hue: resolvedAccent?.hue).value
			StartupTimeline.shared.mark("theme colors applied")
		}
	}

	// Scores the artwork's Home composition off the main actor. Scores are cached per artwork key,
	// and a result for artwork that is no longer visible is dropped.
	func updateArtworkColorScheme() {
		guard let heroArtwork else {
			homeSchemeSlot.invalidate()
			artworkColorScheme = .dark
			return
		}
		let cacheKey = activeThemeCacheKey
		let cache = homeLuminanceCache
		homeSchemeSlot.replace { [weak self] token in
			guard let self else { return }
			let score = await cache.score(for: heroArtwork, cacheKey: cacheKey)
			guard self.homeSchemeSlot.owns(token),
				self.heroArtwork === heroArtwork,
				self.activeThemeCacheKey == cacheKey
			else { return }
			guard let score else {
				self.artworkColorScheme = .dark
				return
			}
			self.artworkColorScheme = HomeLuminance.colorScheme(
				for: score, previous: self.artworkColorScheme)
		}
	}

	// The wordmark pill never uses this; it always stays dark.
	package func homeColorScheme(for theme: HomeTheme) -> ColorScheme {
		switch theme {
		case .automatic: artworkColorScheme
		case .dark: .dark
		case .light: .light
		}
	}

	func updateDynamicAppIcon(hue: Double?) {
		guard !hasCustomAppIcon else { return }
		if usesDynamicTheme(), let hue {
			let persisted = preferences.lastAppliedDynamicIcon()
			let bundleIconIsStale =
				persisted?.build != appBuild || !Self.hueIsUnchanged(hue, from: persisted?.hue)
			// Always render: the initial `currentIcon` comes from Finder, which may return the
			// bundle's custom icon inside the system's legacy-icon frame at a reduced size.
			guard let tinted = dynamicIconRenderer(hue) else {
				resetDynamicLauncherIcon()
				return
			}
			applyDynamicLauncherIcon(tinted, persistToBundle: bundleIconIsStale)
			if bundleIconIsStale {
				preferences.setLastAppliedDynamicIcon(hue: hue, build: appBuild)
			}
		} else {
			resetDynamicLauncherIcon()
			preferences.clearLastAppliedDynamicIcon()
		}
	}

	private static func hueIsUnchanged(_ hue: Double, from previous: Double?) -> Bool {
		guard let previous else { return false }
		let delta = abs(hue - previous)
		return min(delta, 1 - delta) < AppConstants.Icon.dynamicIconHueChangeTolerance
	}

	private func applyThemeAccent(_ extracted: ExtractedAccent?) {
		dynamicThemeHue = extracted?.hue
		accentColor = extracted?.accentColor ?? LauncherVisuals.cyan
	}

	private func applyDynamicLauncherIcon(_ image: NSImage, persistToBundle: Bool) {
		guard !launcherIconManager.apply(image, persistToBundle: persistToBundle) else { return }
		log.error(.customization, "dynamic-icon-persist-failed")
	}

	private func resetDynamicLauncherIcon() {
		guard !launcherIconManager.reset() else { return }
		log.error(.customization, "bundled-icon-restore-failed")
	}
}
