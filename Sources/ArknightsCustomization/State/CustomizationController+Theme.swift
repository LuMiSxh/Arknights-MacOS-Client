// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import Foundation

extension CustomizationController {
	// Keeps Dynamic Theme state aligned with the current artwork and the region supplied by the
	// caller, while rejecting a delayed extraction for artwork that is no longer visible.
	package func updateThemeColor() {
		let themeOperationID = UUID()
		self.themeOperationID = themeOperationID
		guard usesDynamicTheme(), let heroArtwork else {
			dynamicThemeHue = nil
			accent = nil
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
			self.applyThemeAccent(extracted)
			self.updateDynamicAppIcon(hue: extracted?.hue)
			await self.startOperatorPresetIconRefresh(hue: extracted?.hue).value
			StartupTimeline.shared.mark("theme colors applied")
		}
	}

	// Scores the artwork's Home composition off the main actor. Scores are cached per artwork key,
	// and a result for artwork that is no longer visible is dropped.
	func updateArtworkTone() {
		guard let heroArtwork else {
			homeSchemeSlot.invalidate()
			artworkTone = .dark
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
				self.artworkTone = .dark
				return
			}
			self.artworkTone = HomeLuminance.tone(for: score, previous: self.artworkTone)
		}
	}

	@discardableResult
	func updateDynamicAppIcon(hue: Double?) -> Task<Void, Never>? {
		guard !hasCustomAppIcon else {
			dynamicIconSlot.invalidate()
			return nil
		}
		return dynamicIconSlot.replace { [weak self] token in
			guard let self else { return }
			guard self.usesDynamicTheme(), let hue else {
				self.preferences.clearLastAppliedDynamicIcon()
				await self.resetDynamicLauncherIcon()
				return
			}
			// Always render: the initial `currentIcon` comes from Finder, which may return the
			// bundle's custom icon inside the system's legacy-icon frame at a reduced size.
			let tinted = await self.dynamicIconRenderer(hue)
			guard self.ownsDynamicIcon(token) else { return }
			guard let tinted else {
				await self.resetDynamicLauncherIcon()
				return
			}
			await self.applyDynamicLauncherIcon(tinted.image, hue: hue, token: token)
		}
	}

	private func ownsDynamicIcon(_ token: TaskSlot.Token) -> Bool {
		dynamicIconSlot.owns(token) && !hasCustomAppIcon
	}

	private static func hueIsUnchanged(_ hue: Double, from previous: Double?) -> Bool {
		guard let previous else { return false }
		let delta = abs(hue - previous)
		return min(delta, 1 - delta) < AppConstants.Icon.dynamicIconHueChangeTolerance
	}

	private func applyThemeAccent(_ extracted: ExtractedAccent?) {
		dynamicThemeHue = extracted?.hue
		accent = extracted
	}

	/// Saves the icon to the bundle only when the bundle has another hue or comes from another build.
	private func applyDynamicLauncherIcon(
		_ image: NSImage, hue: Double, token: TaskSlot.Token
	) async {
		let persisted = preferences.lastAppliedDynamicIcon()
		guard persisted?.build != appBuild || !Self.hueIsUnchanged(hue, from: persisted?.hue)
		else {
			await launcherIconManager.show(image)
			return
		}
		// Until the write is done the bundle holds an unknown icon. With no record, a quit or a
		// newer hue in between always leads to another write.
		preferences.clearLastAppliedDynamicIcon()
		let outcome = await launcherIconManager.apply(image)
		if outcome == .rejected { log.error(.customization, "dynamic-icon-persist-failed") }
		guard outcome == .written, ownsDynamicIcon(token) else { return }
		preferences.setLastAppliedDynamicIcon(hue: hue, build: appBuild)
	}

	private func resetDynamicLauncherIcon() async {
		guard await launcherIconManager.resetIfNeeded() == .rejected else { return }
		log.error(.customization, "bundled-icon-restore-failed")
	}
}
