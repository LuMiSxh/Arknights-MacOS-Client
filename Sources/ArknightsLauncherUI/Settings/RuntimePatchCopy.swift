// SPDX-License-Identifier: MPL-2.0

import ArknightsCore

/// The label and explanation both settings panels show for a runtime patch.
extension RuntimePatch {
	var label: String {
		switch self {
		case .aceImports: "Anti-cheat imports"
		case .appContainer: "Sandbox support"
		case .winsock: "Address sorting"
		case .menu: "Command-Q quit"
		case .audio: "Sound output follow"
		case .aceTiming: "Anti-cheat timing"
		case .aceDispatcher: "Anti-cheat lookup"
		case .aceRosetta: "Rosetta workarounds"
		case .eflags: "CPU flag carry"
		case .hybridThread: "Thread start fix"
		case .loaderLink: "App name"
		case .squircleIcon: "Rounded Dock icon"
		case .kosmicKrispDLSS: "DLSS and Frame Generation"
		}
	}

	var detail: String {
		switch self {
		case .aceImports:
			"Provides the Windows functions that the anti-cheat module imports. Turning it off can stop the game from starting."
		case .appContainer:
			"Provides the Windows sandbox functions that the sign-in window needs. Turning it off can break sign-in."
		case .winsock:
			"Adds a network call that the sign-in window uses to look up addresses. Turning it off can slow or break sign-in."
		case .menu:
			"Quits the game with Command-Q from the app menu. Off restores Wine’s Command-Option-Q."
		case .audio:
			"Moves game sound to the new output when you switch speakers or headphones."
		case .aceTiming:
			"Fixes a timing wait that the anti-cheat module uses. Turning it off can freeze or crash the game."
		case .aceDispatcher:
			"Answers a function lookup that the anti-cheat module makes at start. Turning it off can stop the game from starting."
		case .aceRosetta:
			"Handles CPU instructions that Rosetta lacks and the anti-cheat module uses. Turning it off can crash the game."
		case .eflags:
			"Keeps CPU status flags intact when the ARM64 runtime runs x64 code. Turning it off can cause crashes."
		case .hybridThread:
			"Repairs how threads start in mixed ARM64 and x64 code. Turning it off can cause crashes."
		case .loaderLink:
			"Shows the game’s own name instead of Wine in the menu bar and Dock. Off restores Wine’s name."
		case .squircleIcon:
			"Draws the game’s Dock icon with the rounded corners of macOS app icons. Off shows the icon as Wine reads it."
		case .kosmicKrispDLSS:
			"Enables MetalFX-backed DLSS Super Resolution and Frame Generation on KosmicKrisp. Turning it off falls back to FSR 3."
		}
	}
}
