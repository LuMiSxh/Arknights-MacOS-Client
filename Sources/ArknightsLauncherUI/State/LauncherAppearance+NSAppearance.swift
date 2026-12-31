// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsDesignSystem
import QuartzCore

extension LauncherAppearance {
	/// nil follows the system; the named appearances pin the whole app, including native controls.
	package var nsAppearance: NSAppearance? {
		switch self {
		case .system: nil
		case .light: NSAppearance(named: .aqua)
		case .dark: NSAppearance(named: .darkAqua)
		}
	}
}

extension NSApplication {
	/// Changes the appearance while the old look of each launcher window fades out.
	///
	/// Core Animation fades the layers themselves, so no view lies above the content: clicks pass
	/// through, a second change replaces a running fade, and nothing is left to remove.
	package func fadeAppearance(to appearance: LauncherAppearance) {
		for window in windows where window.isVisible && (window.isSheet || window.isMainWindow) {
			// The frame view also holds the title bar and the dimming behind a sheet.
			let fade = CATransition()
			fade.type = .fade
			fade.duration = LauncherMotion.LayerTransition.fadeDuration
			window.contentView?.superview?.layer?.add(fade, forKey: "appearance")
		}
		self.appearance = appearance.nsAppearance
	}
}
