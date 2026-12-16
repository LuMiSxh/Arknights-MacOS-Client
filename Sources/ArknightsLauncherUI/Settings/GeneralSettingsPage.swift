// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import SwiftUI

struct GeneralSettingsPage: View {
	@Bindable var settings: LauncherPreferencesController

	var body: some View {
		SettingsPage(
			title: "General",
			subtitle: "Startup and window behavior"
		) {
			SettingsPanel(title: "Launching") {
				SettingsActionRow(
					title: "After launching",
					detail:
						"Controls the launcher window after the game opens. Hiding moves controls to the menu bar."
				) {
					AdaptiveSegmentedControl(
						selection: $settings.afterLaunchBehavior,
						options: LauncherAfterLaunchBehavior.allCases
					) { behavior in
						Text(afterLaunchTitle(behavior))
					}
				}
				SettingsHairline()
				SettingsActionRow(
					title: "Skip launcher on startup",
					detail:
						"Starts the last server directly and quits when the game closes. Hold Option while opening the app to open the launcher. Opens automatically when an update or setup needs attention."
				) {
					SettingsToggle(
						"Skip launcher on startup",
						isOn: $settings.skipsLauncherOnStartup
					)
				}
			}
		}
	}

	private func afterLaunchTitle(_ behavior: LauncherAfterLaunchBehavior) -> String {
		switch behavior {
		case .keepOpen: "Keep open"
		case .hide: "Hide"
		case .hideAndQuit: "Hide and quit"
		}
	}
}
