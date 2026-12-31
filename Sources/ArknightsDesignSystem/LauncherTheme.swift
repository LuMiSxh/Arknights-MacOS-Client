// SPDX-License-Identifier: MPL-2.0

import SwiftUI

/// Resolved colors for one presentation root: a smoked sheet, neutral surfaces, and HSB accent
/// roles. Apply `.launcherTheme(accent:)` at the root; views read `\.launcherTheme`.
package struct LauncherTheme: Equatable, Sendable {
	package let scrim: Color
	package let sheetTint: Color
	// The sheet color without transparency, for windows that must not show the artwork.
	package let sheetSolid: Color
	package let modalTint: Color
	package let modalDim: Color
	package let hairline: Color
	/// Modal edge, a little brighter than `hairline` so the card separates from the dimmed sheet.
	let dialogHairline: Color
	package let groupFill: Color
	let rowDivider: Color
	package let footerFill: Color
	/// Quiet filled neutral for secondary controls.
	package let controlFill: Color
	package let controlStroke: Color
	package let hoverTint: Color
	package let trackFill: Color
	let trackStroke: Color
	/// Neutral row selection behind the accent tick.
	let neutralFill: Color

	package let textPrimary: Color
	package let textSecondary: Color
	package let textTertiary: Color

	/// Solid fill for primary controls, the segment thumb and toggles.
	package let accentFill: Color
	/// Text and icons on surfaces.
	package let accentInk: Color
	package let accentGlassTint: Color
	package let accentGlassStroke: Color
	/// Footer pill fill. Light mode uses a frosted white so dark accent ink stays readable on it.
	let footerGlassTint: Color

	/// Solid fill for destructive controls.
	package let danger: Color
	/// Label on a danger button: near-white pink in dark mode, so it stays readable on the red glass.
	let dangerInk: Color
	/// Danger text on neutral surfaces. Light mode darkens the hue to 4.5:1 on the danger button.
	package let dangerText: Color
	/// Solid fill for destructive HUD and icon controls.
	let dangerSurface: Color
	let dangerGlassTint: Color
	let dangerGlassStroke: Color
	/// Solid fill for cautionary controls and toggles.
	package let warning: Color
	/// Warning text and icons on neutral surfaces. Light mode darkens the hue to 4.5:1 on the sheet.
	package let warningInk: Color
	let warningGlassTint: Color
	let warningGlassStroke: Color
	/// Success text and icons on neutral surfaces. Light mode darkens the hue to 4.5:1 on the sheet.
	package let successInk: Color

	/// Used only when no artwork accent is available: dark, active, and the cyan accent.
	package static let fallback = LauncherTheme(
		accent: LauncherVisuals.cyan, colorScheme: .dark, isActive: true,
		increasedContrast: false, reduceTransparency: false)

	/// Chromatic glass: a faint tint under the label and a matching stroke.
	private enum Glass {
		static let tintOpacity = 0.14
		static let strokeOpacity = 0.40
	}

	/// Danger hue: 350 degrees, in turns.
	private static let dangerHue = 350.0 / 360
	/// Dark-mode semantic colors. These keep the values the app used before the light-mode roles.
	private static let dangerForeground = Color(red: 0.98, green: 0.42, blue: 0.48)
	private static let dangerForegroundHighContrast = Color(red: 1, green: 0.55, blue: 0.60)
	private static let dangerSurfaceRGB = Color(red: 0.69, green: 0.141, blue: 0.231)
	private static let warningRGB = Color(red: 0.91, green: 0.61, blue: 0.21)
	private static let successRGB = Color(red: 0.28, green: 0.78, blue: 0.55)

	init(
		accent: Color, colorScheme: ColorScheme, isActive: Bool, increasedContrast: Bool,
		reduceTransparency: Bool
	) {
		let isDark = colorScheme == .dark
		// Increased contrast raises the neutral edges by about 1.5x.
		let edge = increasedContrast ? 1.5 : 1.0
		let (hue, saturation, brightness) = Self.hsb(of: accent)
		// Inactive windows keep each role's brightness and drop its saturation, so the window
		// reads as graphite.
		func tone(hue: Double, saturation: Double, brightness: Double) -> Color {
			Color(hue: hue, saturation: isActive ? saturation : 0, brightness: brightness)
		}
		func ink(_ dark: Double, _ light: Double) -> Color {
			isDark ? Color.white.opacity(dark) : Color.black.opacity(light)
		}

		let primaryText = isDark ? Color.white.opacity(0.92) : Self.hex(0x16161E)
		// Graphite tinted toward the commissioned artwork's dusk violet; the website uses the same base.
		let sheetBase = isDark ? Self.hex(0x14141C) : Self.hex(0xF9F9FC)
		let secondaryOpacity =
			increasedContrast ? (isDark ? 0.78 : 0.82) : (isDark ? 0.62 : 0.68)
		let tertiaryOpacity =
			increasedContrast ? (isDark ? 0.62 : 0.68) : (isDark ? 0.46 : 0.56)
		let fill =
			isActive ? accent : tone(hue: hue, saturation: saturation, brightness: brightness)
		let danger = tone(hue: Self.dangerHue, saturation: 0.72, brightness: isDark ? 0.92 : 0.72)

		scrim = Color.black.opacity(isDark ? 0.40 : 0.16)
		// Reduced transparency makes the sheet and modal opaque.
		sheetTint = sheetBase.opacity(reduceTransparency ? 1 : (isDark ? 0.90 : 0.94))
		sheetSolid = sheetBase
		modalTint = sheetBase.opacity(reduceTransparency ? 1 : 0.94)
		modalDim = Color.black.opacity(isDark ? 0.40 : 0.20)
		hairline = ink(0.08 * edge, 0.08 * edge)
		dialogHairline = ink(0.10 * edge, 0.08 * edge)
		groupFill = isDark ? Color.white.opacity(0.05) : Color.white.opacity(0.88)
		rowDivider = ink(0.06, 0.06)
		footerFill = Color.black.opacity(isDark ? 0.16 : 0.03)
		controlFill = ink(0.08, 0.05)
		controlStroke = ink(0.10 * edge, 0.08 * edge)
		hoverTint = ink(0.04, 0.04)
		trackFill = ink(0.06, 0.05)
		trackStroke = ink(0.08 * edge, 0.06 * edge)
		neutralFill = ink(0.08, 0.06)

		textPrimary = primaryText
		textSecondary = primaryText.opacity(secondaryOpacity)
		textTertiary = primaryText.opacity(tertiaryOpacity)

		accentFill = fill
		accentInk =
			isDark
			? Self.darkInk(from: fill, on: fill)
			: Self.legibleInk(
				fill,
				on: Self.tintedSurfaceLuminance(
					of: fill, isDark: false, share: Self.accentGlassShare),
				lightening: false)
		accentGlassTint = fill.opacity(Glass.tintOpacity)
		accentGlassStroke = fill.opacity(Glass.strokeOpacity)
		footerGlassTint = isDark ? fill.opacity(Glass.tintOpacity) : Color.white.opacity(0.80)

		self.danger = danger
		dangerInk =
			isDark ? tone(hue: Self.dangerHue, saturation: 0.22, brightness: 1) : danger
		let dangerGlassShare = isDark ? 0.36 : 0.40
		// Red reads darker than the accents on the glass backplate, so it needs a stronger tint.
		dangerText =
			isDark
			? Self.darkInk(
				from: increasedContrast
					? Self.dangerForegroundHighContrast : Self.dangerForeground,
				on: danger)
			: Self.legibleInk(
				danger,
				on: Self.tintedSurfaceLuminance(
					of: danger, isDark: false, share: dangerGlassShare),
				lightening: false)
		dangerSurface = Self.dangerSurfaceRGB
		dangerGlassTint = danger.opacity(dangerGlassShare)
		dangerGlassStroke = danger.opacity(Glass.strokeOpacity)
		// Warning and success surfaces keep their brand values. Only the ink adapts to the mode.
		warning = Self.warningRGB
		warningInk =
			isDark
			? Self.darkInk(from: Self.warningRGB, on: Self.warningRGB)
			: Self.lightInk(from: Self.warningRGB)
		warningGlassTint = Self.warningRGB.opacity(
			LauncherVisuals.Control.enabledChromaticSurfaceOpacity)
		warningGlassStroke = Self.warningRGB.opacity(
			LauncherVisuals.Control.enabledChromaticBorderOpacity)
		successInk = isDark ? Self.successRGB : Self.lightInk(from: Self.successRGB)
	}

	private static func hsb(
		of color: Color
	) -> (
		hue: Double, saturation: Double, brightness: Double
	) {
		let rgb = encodedRGB(of: color)
		let maximum = rgb.max()
		let delta = maximum - rgb.min()
		let saturation = maximum == 0 ? 0 : delta / maximum
		var hue = 0.0
		if delta > 0 {
			// Each sector spans a sixth of the wheel; `hue` is in turns.
			if maximum == rgb.x {
				hue = ((rgb.y - rgb.z) / delta / 6 + 1).truncatingRemainder(dividingBy: 1)
			} else if maximum == rgb.y {
				hue = ((rgb.z - rgb.x) / delta + 2) / 6
			} else {
				hue = ((rgb.x - rgb.y) / delta + 4) / 6
			}
		}
		return (hue, saturation, maximum)
	}

	/// The sRGB-encoded channels of a color.
	private static func encodedRGB(of color: Color) -> SIMD3<Double> {
		let resolved = color.resolve(in: EnvironmentValues())
		// `Color.Resolved` reports linear light, so encode each channel.
		return SIMD3(
			encodedSRGB(Double(resolved.linearRed)),
			encodedSRGB(Double(resolved.linearGreen)),
			encodedSRGB(Double(resolved.linearBlue)))
	}

	private static func color(_ rgb: SIMD3<Double>) -> Color {
		Color(.sRGB, red: rgb.x, green: rgb.y, blue: rgb.z)
	}

	private static func luminance(of color: Color) -> Double {
		let resolved = color.resolve(in: EnvironmentValues())
		return 0.2126 * Double(resolved.linearRed) + 0.7152 * Double(resolved.linearGreen)
			+ 0.0722 * Double(resolved.linearBlue)
	}

	/// Accent share of the control surface. Matches macOS 27 glass, where accent rgb(88,92,214)
	/// measures rgb(54,56,100) in dark mode and about 3.4:1 against itself in light mode.
	private static let accentGlassShare = 0.365

	/// Luminance of a control surface: the mode's neutral base mixed with the fill at `share`.
	private static func tintedSurfaceLuminance(
		of fill: Color, isDark: Bool, share: Double
	) -> Double {
		let base = encodedRGB(of: hex(isDark ? 0x232323 : 0xF9F9FC))
		return luminance(of: color(base + (encodedRGB(of: fill) - base) * share))
	}

	/// Moves a color towards white, or lowers its brightness, only as far as needed for
	/// readable text, keeping the hue. A color that already passes stays unchanged.
	private static func legibleInk(
		_ ink: Color, on surfaceLuminance: Double, lightening: Bool
	) -> Color {
		// WCAG asks for 4.5:1. Real glass measures slightly below the modelled surface.
		let target = 4.7
		func passes(_ candidate: Color) -> Bool {
			let inkLuminance = luminance(of: candidate)
			return (max(inkLuminance, surfaceLuminance) + 0.05)
				/ (min(inkLuminance, surfaceLuminance) + 0.05) >= target
		}
		let rgb = encodedRGB(of: ink)
		var candidate = ink
		var step = 0.0
		while !passes(candidate), step < 1 {
			step = min(step + 0.03, 1)
			// Scaling every channel lowers HSB brightness and keeps hue and saturation.
			candidate = color(
				lightening
					? rgb + (SIMD3(repeating: 1) - rgb) * step
					: rgb * max(1 - step / max(rgb.max(), step), 0))
		}
		return candidate
	}

	/// Encodes one linear-light channel as sRGB.
	private static func encodedSRGB(_ linear: Double) -> Double {
		let clamped = min(max(linear, 0), 1)
		return clamped <= 0.0031308 ? 12.92 * clamped : 1.055 * pow(clamped, 1 / 2.4) - 0.055
	}

	/// Lightens a color for dark-mode text on a control surface tinted with `fill`.
	private static func darkInk(from color: Color, on fill: Color) -> Color {
		legibleInk(
			color,
			on: tintedSurfaceLuminance(of: fill, isDark: true, share: accentGlassShare),
			lightening: true)
	}

	/// Darkens a semantic color for text on the light sheet.
	private static func lightInk(from color: Color) -> Color {
		legibleInk(color, on: 0.955, lightening: false)
	}

	private static func hex(_ value: UInt32) -> Color {
		Color(
			red: Double((value >> 16) & 0xFF) / 255,
			green: Double((value >> 8) & 0xFF) / 255,
			blue: Double(value & 0xFF) / 255)
	}
}

extension EnvironmentValues {
	@Entry package var launcherTheme = LauncherTheme.fallback
}

extension View {
	/// Injects the launcher theme for this presentation root, resolved from the environment.
	package func launcherTheme(accent: Color) -> some View {
		modifier(LauncherThemeModifier(accent: accent))
	}
}

private struct LauncherThemeModifier: ViewModifier {
	let accent: Color
	@Environment(\.colorScheme) private var colorScheme
	@Environment(\.appearsActive) private var appearsActive
	@Environment(\.colorSchemeContrast) private var colorSchemeContrast
	@Environment(\.accessibilityReduceTransparency) private var reduceTransparency

	func body(content: Content) -> some View {
		content.environment(
			\.launcherTheme,
			LauncherTheme(
				accent: accent, colorScheme: colorScheme, isActive: appearsActive,
				increasedContrast: colorSchemeContrast == .increased,
				reduceTransparency: reduceTransparency))
	}
}
