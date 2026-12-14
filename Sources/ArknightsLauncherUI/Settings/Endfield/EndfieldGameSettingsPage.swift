// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsGameInstallation
import SwiftUI

struct EndfieldGameSettingsPage: View {
	@Bindable var preferences: EndfieldPreferences
	let isLocked: Bool
	@State private var isStepministratorDisableConfirmPresented = false
	@Environment(\.launcherTheme) private var theme

	var body: some View {
		SettingsPage(
			title: "Game",
			subtitle:
				"Configure display, performance, and KosmicKrisp options for Arknights: Endfield."
		) {
			SettingsPanel(title: "Display and performance") {
				SettingsActionRow(
					title: "Retina resolution",
					detail: "Renders the game at native Retina pixel density on HiDPI displays."
				) {
					SettingsToggle("Retina resolution", isOn: $preferences.retinaMode)
						.disabled(isLocked)
				}
				SettingsActionRow(
					title: "Metal Performance HUD",
					detail: "Shows Apple’s Metal frame-rate and GPU overlay while the game runs."
				) {
					SettingsToggle(
						"Metal Performance HUD", isOn: $preferences.usesMetalPerformanceHUD
					)
					.disabled(isLocked)
				}
				SettingsActionRow(
					title: "Game Mode",
					detail: "Prioritizes CPU and GPU resources for the game on macOS."
				) {
					SettingsToggle("Game Mode", isOn: $preferences.usesGameMode)
						.disabled(isLocked)
				}
				SettingsActionRow(
					title: "Launch through Games.exe",
					detail:
						"Starts the official Games.exe starter directly instead of Endfield.exe. Only available when Official launcher helper is off."
				) {
					SettingsToggle(
						"Launch through Games.exe",
						isOn: $preferences.launchesThroughOfficialStarter,
						tint: theme.danger
					)
					.disabled(isLocked || preferences.usesStepministrator)
				}
			}

			EndfieldRuntimePatchesPanel(preferences: preferences, isLocked: isLocked)

			SettingsPanel(title: "Danger zone", tone: .danger) {
				SettingsActionRow(
					title: "Official launcher helper",
					detail:
						"Starts Endfield through stepministrator and the official starter so parent-process checks pass. Turning this off launches Endfield.exe directly and may stop the game from starting."
				) {
					SettingsToggle(
						"Official launcher helper",
						isOn: Binding(
							get: { preferences.usesStepministrator },
							set: { isOn in
								if isOn {
									preferences.usesStepministrator = true
								} else {
									isStepministratorDisableConfirmPresented = true
								}
							}
						),
						tint: theme.danger
					)
					.disabled(isLocked)
				}
				SettingsActionRow(
					title: "Launch through Games.exe",
					detail:
						"Starts the official Games.exe starter directly instead of Endfield.exe. Only available when Official launcher helper is off."
				) {
					SettingsToggle(
						"Launch through Games.exe",
						isOn: $preferences.launchesThroughOfficialStarter,
						tint: theme.danger
					)
					.disabled(isLocked || preferences.usesStepministrator)
				}
			}
		}
		.confirmationDialog(
			"Turn Off Official Launcher Helper?",
			isPresented: $isStepministratorDisableConfirmPresented,
			titleVisibility: .visible
		) {
			Button("Turn Off Official Launcher Helper", role: .destructive) {
				preferences.usesStepministrator = false
			}
			Button("Cancel", role: .cancel) {}
		} message: {
			Text(
				"Endfield checks that its parent process is the official Games.exe starter. Launching Endfield.exe directly may refuse to start unless the game removes that check."
			)
		}
	}
}
