// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import SwiftUI

private let musicURLMinimumWidth: CGFloat = 220
private let musicURLIdealWidth: CGFloat = 252
private let musicURLMaximumWidth: CGFloat = 280
private let volumeSliderWidth: CGFloat = 140
private let volumeLabelMinimumWidth: CGFloat = 36

struct GeneralSettingsPage: View {
	@Environment(\.launcherTheme) private var theme
	@Bindable var settings: LauncherPreferencesController
	let lifecycle: LauncherLifecycleStore
	let restartOnboarding: () -> Void

	var body: some View {
		SettingsPage(
			title: "General",
			subtitle: "Startup, window behavior, music, and setup"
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

			SettingsPanel(title: "Music") {
				SettingsActionRow(
					title: "Launcher music",
					detail: "Plays a YouTube playlist in the launcher. Pauses while the game runs."
				) {
					SettingsToggle(
						"Launcher music",
						isOn: $settings.playsLauncherMusic,
					)
				}

				if settings.playsLauncherMusic {
					SettingsHairline()
					SettingsActionRow(
						title: "Music URL",
						detail: "Sets the YouTube video or playlist that plays."
					) {
						ThemedTextField(
							"Music URL",
							prompt: "YouTube link",
							text: $settings.launcherMusicURL,
							systemImage: "link",
						)
						.frame(
							minWidth: musicURLMinimumWidth,
							idealWidth: musicURLIdealWidth,
							maxWidth: musicURLMaximumWidth
						)
					}
					SettingsHairline()
					SettingsActionRow(
						title: "Volume"
					) {
						HStack(spacing: LauncherTokens.Spacing.control) {
							Image(systemName: "speaker.fill")
								.font(.caption)
								.foregroundStyle(theme.textSecondary)
								.accessibilityHidden(true)
							SettingsSlider(
								value: $settings.launcherMusicVolume,
								range: 0...1,
								step: 0.05,
								width: volumeSliderWidth
							)
							.accessibilityLabel("Volume")
							.accessibilityValue(
								Text(
									"\(Int(settings.launcherMusicVolume * 100))%"
								)
							)
							Image(systemName: "speaker.wave.3.fill")
								.font(.caption)
								.foregroundStyle(theme.textSecondary)
								.accessibilityHidden(true)
							Text(
								"\(Int(settings.launcherMusicVolume * 100))%"
							)
							.font(LauncherTokens.Typography.progressCaption)
							.foregroundStyle(theme.textSecondary)
							.frame(minWidth: volumeLabelMinimumWidth, alignment: .trailing)
						}
					}
					SettingsHairline()
					SettingsActionRow(
						title: "Now playing",
						detail: "Shows the current track and playback controls on the Home screen."
					) {
						SettingsToggle(
							"Now playing",
							isOn: $settings.showsPlayingMusic,
						)
					}
				}
			}

			SettingsPanel(title: "Setup") {
				if lifecycle.activity.isGameActive, let reason = lifecycle.activity.lockReason {
					SettingsFootnote(reason)
				}
				SettingsActionRow(
					title: "Setup assistant",
					detail: "Go through the first-run questions again."
				) {
					CapsuleActionButton(
						title: "Run Setup Again…", systemImage: "wand.and.stars",
						tone: .neutral, presentation: .compact,
						action: restartOnboarding
					)
					.disabled(lifecycle.activity.isGameActive)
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
