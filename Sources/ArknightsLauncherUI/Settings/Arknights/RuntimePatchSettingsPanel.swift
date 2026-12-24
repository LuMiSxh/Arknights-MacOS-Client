// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import SwiftUI

/// One switch per runtime patch. Turning a patch off asks first, because it can break the game.
struct RuntimePatchSettingsPanel: View {
	@Bindable var preferences: ArknightsPreferences
	let lane: RuntimeLane
	let isLocked: Bool
	@State private var pendingTurnOff: RuntimePatch?
	@Environment(\.launcherTheme) private var theme

	private var patches: [RuntimePatch] {
		RuntimePatch.allCases.filter { $0.lanes.contains(lane) }
	}

	var body: some View {
		SettingsPanel(title: "Runtime patches", tone: .warning) {
			SettingsFootnote(
				"Keep the default settings unless you know what a patch does."
			)
			ForEach(patches, id: \.self) { patch in
				SettingsActionRow(title: patch.label, detail: patch.detail) {
					SettingsToggle(patch.label, isOn: binding(for: patch), tint: theme.warning)
						.disabled(isLocked)
				}
			}
			SettingsActionRow(
				title: "Restore defaults",
				detail: "Turns every runtime patch back on."
			) {
				CapsuleActionButton(
					title: "Restore Defaults", systemImage: "arrow.counterclockwise",
					tone: .neutral, presentation: .compact
				) {
					preferences.disabledRuntimePatches = []
				}
				.disabled(isLocked || preferences.disabledRuntimePatches.isEmpty)
			}
		}
		.confirmationDialog(
			pendingTurnOff.map {
				Text(
					"Turn Off \($0.label)?",
					comment:
						"Confirmation title for disabling a runtime patch: %1$@ is the patch name (e.g. 'Address sorting')."
				)
			} ?? Text(verbatim: ""),
			isPresented: Binding(
				get: { pendingTurnOff != nil },
				set: { if !$0 { pendingTurnOff = nil } }
			),
			titleVisibility: .visible,
			presenting: pendingTurnOff
		) { patch in
			Button(role: .destructive) {
				preferences.disabledRuntimePatches.insert(patch)
			} label: {
				Text(
					"Turn Off \(patch.label)",
					comment:
						"Destructive confirmation button for disabling a runtime patch: %1$@ is the patch name."
				)
			}
			Button("Cancel", role: .cancel) {}
				.keyboardShortcut(.defaultAction)
		} message: { _ in
			Text(
				"The game may break or behave differently. To undo this, turn the patch back on here or choose Restore Defaults."
			)
		}
	}

	/// Turning a patch on needs no warning. Turning it off waits for the confirmation.
	private func binding(for patch: RuntimePatch) -> Binding<Bool> {
		Binding(
			get: { !preferences.disabledRuntimePatches.contains(patch) },
			set: { isOn in
				if isOn {
					preferences.disabledRuntimePatches.remove(patch)
				} else {
					pendingTurnOff = patch
				}
			}
		)
	}
}

extension RuntimePatch {
	fileprivate var label: LocalizedStringResource {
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
		}
	}

	fileprivate var detail: LocalizedStringResource {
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
		}
	}
}
