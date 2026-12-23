// SPDX-License-Identifier: MPL-2.0

import AppKit

/// Switches between a Dock-visible app and a headless menu bar app.
@MainActor
final class ActivationPolicyController {
	private let patchQuitMenuItem: () -> Void

	init(patchQuitMenuItem: @escaping () -> Void) {
		self.patchQuitMenuItem = patchQuitMenuItem
	}

	// `swift run` (used by `just preview`) launches the executable directly rather than
	// through LaunchServices: without a bundle, the process's activation policy isn't
	// guaranteed to be `.regular`, so it can render a frontmost window while keyboard
	// focus stays with whatever app was active before (the terminal, an IDE). Mouse
	// clicks still reach controls since those don't require being the active app.
	func setActivationPolicy(regular: Bool) {
		guard let app = NSApp else { return }
		if regular {
			app.setActivationPolicy(.regular)
			app.activate(ignoringOtherApps: true)
			// Returning from headless mode rebuilds the main menu.
			patchQuitMenuItem()
		} else {
			app.setActivationPolicy(.accessory)
		}
	}
}
