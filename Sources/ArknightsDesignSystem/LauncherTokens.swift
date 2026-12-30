// SPDX-License-Identifier: MPL-2.0

import AppKit
import SwiftUI

/// Spacing, radius, layout, control, and type tokens. Colors and opacities stay in `LauncherVisuals`.
package enum LauncherTokens {
	package enum Spacing {
		package static let hairline: CGFloat = 1
		package static let compact: CGFloat = 4
		package static let control: CGFloat = 8
		package static let content: CGFloat = 12
		package static let panel: CGFloat = 16
		package static let section: CGFloat = 20
		package static let page: CGFloat = 24
		/// Bottom inset above the floating footer in the preset gallery.
		package static let galleryFooterInset: CGFloat = 64
	}

	package enum Layout {
		/// Shared by the Settings and Onboarding navigation rails.
		package static let railWidth: CGFloat = 192
		/// Height of the fade behind the Settings floating footer.
		package static let settingsFooterFade: CGFloat = 94
		/// Square app icon in the About settings header.
		package static let aboutIconSize: CGFloat = 76
		/// Width shared by the bundled document and preset gallery modals.
		package static let modalWidth: CGFloat = 760
		/// Height of the bundled document sheet.
		package static let documentModalHeight: CGFloat = 600
		/// Height of the preset gallery sheet.
		package static let presetGalleryModalHeight: CGFloat = 572
		/// Failure sheet size without a support code.
		package static let failureSheetWidth: CGFloat = 620
		package static let failureSheetHeight: CGFloat = 432
		/// Failure sheet size with a support code.
		package static let failureSheetWidthWithCode: CGFloat = 720
		package static let failureSheetHeightWithCode: CGFloat = 600
		/// Default size of the launcher popup sheet.
		package static let popupWidth: CGFloat = 620
		package static let popupDefaultHeight: CGFloat = 430
		package static let popupMaximumHeight: CGFloat = 600
		/// Smallest size a themed modal shrinks to in a small window.
		package static let modalMinimumWidth: CGFloat = 480
		package static let modalMinimumHeight: CGFloat = 320
		/// Size of the wordmark in the Home top bar.
		package static let wordmarkWidth: CGFloat = 244
		package static let wordmarkHeight: CGFloat = 68
		package static let wordmarkShadowRadius: CGFloat = 9
		package static let wordmarkShadowYOffset: CGFloat = 3
		/// Height of the fade behind a floating footer.
		package static let footerFadeHeight: CGFloat = 56
		/// Size of an avatar tile in the preset gallery.
		package static let presetAvatarTileSize: CGFloat = 104
		/// Height of a wallpaper thumbnail in the preset gallery.
		package static let presetThumbnailHeight: CGFloat = 104
		/// Minimum height of the gallery loading and empty states.
		package static let galleryPlaceholderMinHeight: CGFloat = 240
		/// Width of one field in the custom window size row.
		package static let windowSizeFieldWidth: CGFloat = 96
		/// Size of the readability gradient field under the Home branding.
		package static let readabilityFieldWidth: CGFloat = 680
		package static let readabilityFieldHeight: CGFloat = 392
		package static let readabilityFieldBlurRadius: CGFloat = 3
		/// Top inset of the Home top bar, keeping the wordmark clear of the traffic lights.
		package static let homeTopBarTopPadding: CGFloat = 32
		/// Width of a navigation rail row's leading icon.
		static let railIconWidth: CGFloat = 20
		static let railSelectionTickWidth: CGFloat = 3
		static let railSelectionTickHeight: CGFloat = 14
		static let railSelectionTickLeading: CGFloat = 2
		/// Accent length of the rule under a settings page header.
		static let sectionAccentRuleWidth: CGFloat = 72
		static let sectionAccentRuleHeight: CGFloat = 3
		/// Fixed width of the selected-region checkmark in the status HUD pill.
		package static let hudCheckmarkWidth: CGFloat = 16
		/// Horizontal inset of an expanded HUD pill's header.
		static let hudExpandedHorizontalPadding: CGFloat = 14
	}

	package enum Radius {
		package static let control: CGFloat = 10
		package static let panel: CGFloat = 16
		static let hudPill: CGFloat = 22
		static let railRow: CGFloat = 8
		/// Default corner radius for the modal surface kind.
		static let glassModal: CGFloat = 20
		/// Default corner radius for the grouped surface kind.
		static let glassGroup: CGFloat = 12
	}

	/// Button and field insets. Buttons and text fields share the standard horizontal and
	/// vertical padding.
	enum ControlPadding {
		static let segmentTrack: CGFloat = 4
		static let segmentHorizontal: CGFloat = 10
		static let segmentVertical: CGFloat = 4
		/// Vertical inset inside a settings panel row.
		static let settingsRowVertical: CGFloat = 10
	}

	package enum Control {
		package static let borderWidth: CGFloat = 1
		static let focusWidth: CGFloat = 2
		static let standardHorizontalPadding: CGFloat = 12
		static let standardVerticalPadding: CGFloat = 6
		/// Capsule buttons and menu fields grow together, so both read one table.
		static func horizontalPadding(for controlSize: ControlSize) -> CGFloat {
			switch controlSize {
			case .mini, .small: 8
			case .large, .extraLarge: 16
			default: standardHorizontalPadding
			}
		}

		static func verticalPadding(for controlSize: ControlSize) -> CGFloat {
			switch controlSize {
			case .mini, .small: 4
			case .large, .extraLarge: 8
			default: standardVerticalPadding
			}
		}

		static let hudHorizontalPadding: CGFloat = 12
		static let hudVerticalPadding: CGFloat = 6
		package static let iconButtonSize: CGFloat = 36
		package static let iconButtonGlyphSize: CGFloat = 17
		/// Size of the Settings button in the Home top bar.
		package static let homeSettingsButtonSize: CGFloat = 40
		/// Minimum pointer target for Home controls.
		package static let minimumHitTarget: CGFloat = 44
		/// Matches GlassCapsuleMenu at the default control size: a 16 pt chevron chip plus 2 x 6 pt padding.
		static let fieldHeight: CGFloat = 28
	}

	package enum Typography {
		/// Use `PageTitle` instead of these fonts, because it also styles Chinese characters.
		static let pageTitle = displayTitle(size: pageTitleSize)
		private static let pageTitleSize: CGFloat = 22
		package static let metricValue = Font.title3.monospacedDigit().weight(.semibold)
		/// Tracking for the digits inside a metric value.
		package static let digitTracking: CGFloat = -0.4
		package static let sectionLabel = Font.system(size: 13, weight: .medium)
		package static let control = Font.system(size: 12, weight: .medium)
		package static let statusTitle = Font.system(size: 14, weight: .medium)
		package static let statusPercent = Font.system(size: 16, weight: .medium)
		package static let hudPillCaption = Font.caption.monospacedDigit().weight(.medium)
		package static let progressCaption = Font.caption.monospacedDigit()
		package static let hudControlGlyph = Font.system(size: 13, weight: .medium)
		package static let hudProminentGlyph = Font.system(size: 16, weight: .medium)
		static let menuChevron = Font.system(size: 9, weight: .semibold)
		package static let tagGlyph = Font.system(size: 10, weight: .medium)
		package static let wordmark = Font.system(.title, design: .serif)

		/// The bundled display font. Characters that it lacks, such as CJK, use the fonts that the
		/// medium system font picks for the user's languages. Without this cascade list they are
		/// drawn in a regular weight. The system font stands in when the bundled font did not
		/// register.
		private static func displayTitle(size: CGFloat) -> Font {
			let system = NSFont.systemFont(ofSize: size, weight: .medium)
			guard let display = NSFont(name: "Oswald-Medium", size: size) else {
				return Font(system as CTFont)
			}
			let fallbacks = CTFontCopyDefaultCascadeListForLanguages(
				system as CTFont, Locale.preferredLanguages as CFArray)
			return cascading(display, to: fallbacks as? [NSFontDescriptor] ?? [], size: size)
		}

		/// Chinese characters in a page title, or nil when the interface is not in Chinese or the
		/// title font did not register. The subset holds the characters of the Chinese strings, and
		/// the semibold system font draws any other character through the cascade list.
		static func pageTitleChinese(for locale: Locale) -> Font? {
			guard locale.language.languageCode == .chinese,
				let title = NSFont(name: "GlowSansSC-Condensed-Bold", size: pageTitleSize)
			else { return nil }
			let system = NSFont.systemFont(ofSize: pageTitleSize, weight: .semibold)
			return cascading(title, to: [system.fontDescriptor], size: pageTitleSize)
		}

		/// Returns `font` at `size` with `fallbacks` as its cascade list. Core Text draws a
		/// character that `font` lacks in the first fallback that has it.
		private static func cascading(
			_ font: NSFont, to fallbacks: [NSFontDescriptor], size: CGFloat
		) -> Font {
			let descriptor = font.fontDescriptor.addingAttributes([.cascadeList: fallbacks])
			return Font((NSFont(descriptor: descriptor, size: size) ?? font) as CTFont)
		}

		private static let iconButtonGlyphMinimumSize: CGFloat = 15
		private static let iconButtonGlyphMaximumSize: CGFloat = 20

		/// Glyph size for an icon button, scaled from the 36 pt default and clamped for other sizes.
		package static func iconButtonGlyph(for size: CGFloat) -> Font {
			let scale = size / LauncherTokens.Control.iconButtonSize
			let glyphSize = scale * LauncherTokens.Control.iconButtonGlyphSize
			return .system(
				size: min(max(glyphSize, iconButtonGlyphMinimumSize), iconButtonGlyphMaximumSize),
				weight: .medium)
		}
	}
}
