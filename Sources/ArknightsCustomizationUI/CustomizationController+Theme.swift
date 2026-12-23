// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsCustomization
import ArknightsDesignSystem
import SwiftUI

extension CustomizationController {
	/// The artwork accent, or the fallback cyan when no artwork accent exists.
	package var accentColor: Color {
		accent.map { Color(hue: $0.hue, saturation: $0.saturation, brightness: $0.brightness) }
			?? LauncherVisuals.cyan
	}

	// The wordmark pill never uses this; it always stays dark.
	package func homeColorScheme(for theme: HomeTheme) -> ColorScheme {
		switch theme {
		case .automatic: artworkTone == .light ? .light : .dark
		case .dark: .dark
		case .light: .light
		}
	}
}
