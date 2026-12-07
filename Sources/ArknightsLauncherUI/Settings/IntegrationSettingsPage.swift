// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameRuntime
import SwiftUI

private let timingOptions: [(value: ResetReminderTiming, title: String)] = [
	(.off, "Off"),
	(.atReset, "At reset"),
	(.minutes15, "15 minutes before"),
	(.minutes30, "30 minutes before"),
	(.minutes60, "1 hour before"),
	(.minutes120, "2 hours before"),
]

private let musicURLMinimumWidth: CGFloat = 220
private let musicURLIdealWidth: CGFloat = 252
private let musicURLMaximumWidth: CGFloat = 280
private let volumeSliderWidth: CGFloat = 140
private let volumeLabelMinimumWidth: CGFloat = 36

struct IntegrationSettingsPage<ReminderGameRows: View>: View {
	@Environment(\.launcherTheme) private var theme
	@Bindable var settings: LauncherPreferencesController
	let reminders: ResetReminderController
	let screenshots: GameScreenshotController
	@ViewBuilder let reminderGameRows: ReminderGameRows

	var body: some View {
		SettingsPage(
			title: "Integration",
			subtitle: "Notifications, music, and Discord while the launcher is open"
		) {
			SettingsPanel(title: "Notifications") {
				SettingsActionRow(
					title: "Daily reset reminder",
					detail: "Sets when a notification appears before the 04:00 server reset."
				) {
					GlassMenuPicker(
						selection: $settings.resetReminderTiming,
						options: timingOptions
					)
					.accessibilityLabel("Daily reset reminder")
				}
				if settings.resetReminderTiming != .off {
					reminderGameRows
				}
				if reminders.isAccessDenied {
					SettingsHairline()
					SettingsStatusRow(
						label: "Notifications are off for Arknights Client",
						actionTitle: "Open System Settings",
						action: reminders.openSystemNotificationSettings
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

			ScreenshotsSettingsPanel(
				settings: settings, screenshots: screenshots,
				openNotificationSettings: reminders.openSystemNotificationSettings)

			SettingsPanel(title: "Discord") {
				SettingsActionRow(
					title: "Discord presence",
					detail:
						"Shows the game name, your server, and the session time on your Discord profile while the game runs."
				) {
					SettingsToggle(
						"Discord presence",
						isOn: $settings.showsDiscordPresence,
					)
				}
			}
		}
	}
}
