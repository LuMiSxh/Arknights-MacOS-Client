// SPDX-License-Identifier: MPL-2.0

import SwiftUI
import Testing

@testable import ArknightsDesignSystem

private typealias RGB = SIMD3<Double>

private struct Mode: CustomTestStringConvertible {
	let colorScheme: ColorScheme
	let isActive: Bool

	var testDescription: String { "\(colorScheme), \(isActive ? "active" : "inactive")" }

	static let all = [ColorScheme.dark, .light].flatMap { scheme in
		[true, false].map { Mode(colorScheme: scheme, isActive: $0) }
	}
}

/// Channels are 8-bit sRGB values.
private let measuredAccent = RGB(88, 92, 214)

@MainActor
@Test(
	"Accent ink reaches 4.5:1 on the accent-tinted control surface",
	arguments: [
		measuredAccent,
		RGB(0, 90, 255),
		RGB(120, 16, 24),
		RGB(48, 190, 80),
		RGB(250, 215, 20),
		RGB(83, 205, 249),
		RGB(10, 10, 14),
		RGB(246, 246, 248),
	], Mode.all)
private func accentInkContrast(accent: SIMD3<Double>, mode: Mode) {
	let theme = LauncherTheme(
		accent: Color(
			.sRGB, red: accent.x / 255, green: accent.y / 255, blue: accent.z / 255),
		colorScheme: mode.colorScheme, isActive: mode.isActive,
		increasedContrast: false, reduceTransparency: false)
	let ink = theme.accentInk.resolve(in: EnvironmentValues())
	let inkLuminance = luminance(
		RGB(Double(ink.linearRed), Double(ink.linearGreen), Double(ink.linearBlue)))
	let surfaceLuminance = luminance(linear(surface(accent: accent, mode: mode)))

	let ratio =
		(max(inkLuminance, surfaceLuminance) + 0.05)
		/ (min(inkLuminance, surfaceLuminance) + 0.05)

	#expect(ratio >= 4.5, "contrast \(ratio)")
}

@MainActor
@Test("Danger text reaches 4.5:1 on the danger button surface", arguments: Mode.all)
private func dangerTextContrast(mode: Mode) {
	let theme = LauncherTheme(
		accent: .blue,
		colorScheme: mode.colorScheme, isActive: mode.isActive,
		increasedContrast: false, reduceTransparency: false)
	let ink = theme.dangerText.resolve(in: EnvironmentValues())
	let inkLuminance = luminance(
		RGB(Double(ink.linearRed), Double(ink.linearGreen), Double(ink.linearBlue)))
	let surfaceLuminance = luminance(linear(dangerButtonSurface(mode: mode)))

	let ratio =
		(max(inkLuminance, surfaceLuminance) + 0.05)
		/ (min(inkLuminance, surfaceLuminance) + 0.05)

	#expect(ratio >= 4.5, "contrast \(ratio)")
}

/// The danger button: the neutral base tinted with danger at 36% in dark mode and 40% in light mode.
private func dangerButtonSurface(mode: Mode) -> RGB {
	let isDark = mode.colorScheme == .dark
	return switch (isDark, mode.isActive) {
	case (true, true): RGB(107, 46, 56)
	case (true, false): RGB(107, 107, 107)
	case (false, true): RGB(223, 170, 181)
	case (false, false): RGB(223, 223, 225)
	}
}

private func surface(accent: RGB, mode: Mode) -> RGB {
	let isDark = mode.colorScheme == .dark
	// The dark active value is measured on macOS 27.
	if accent == measuredAccent {
		return switch (isDark, mode.isActive) {
		case (true, true): RGB(54, 56, 100)
		case (true, false): RGB(100, 100, 100)
		case (false, true): RGB(190, 192, 238)
		case (false, false): RGB(236, 236, 238)
		}
	}
	let base = isDark ? RGB(35, 35, 35) : RGB(249, 249, 252)
	// An inactive window keeps the brightness and drops the saturation.
	let fill = mode.isActive ? accent : RGB(repeating: accent.max())
	return base + (fill - base) * 0.365
}

private func linear(_ color: RGB) -> RGB {
	func decode(_ channel: Double) -> Double {
		let value = channel / 255
		return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
	}
	return RGB(decode(color.x), decode(color.y), decode(color.z))
}

private func luminance(_ linear: RGB) -> Double {
	(linear * RGB(0.2126, 0.7152, 0.0722)).sum()
}
