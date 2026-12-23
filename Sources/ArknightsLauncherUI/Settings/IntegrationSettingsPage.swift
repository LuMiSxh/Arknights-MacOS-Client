// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import ArknightsLauncherServices
import SwiftUI

private var timingOptions: [(value: ResetReminderTiming, title: String)] {
	[
		(.off, String(localized: "Off")),
		(.atReset, String(localized: "At reset")),
		(.minutes15, String(localized: "15 minutes before")),
		(.minutes30, String(localized: "30 minutes before")),
		(.minutes60, String(localized: "1 hour before")),
		(.minutes120, String(localized: "2 hours before")),
	]
}

struct IntegrationSettingsPage<ReminderGameRows: View>: View {
	@Bindable var settings: LauncherPreferencesController
	let reminders: ResetReminderController
	let downloadNotifier: DownloadFinishedNotifier
	let screenshots: GameScreenshotController
	@ViewBuilder let reminderGameRows: ReminderGameRows

	var body: some View {
		SettingsPage(
			title: "Integration",
			subtitle: "Notifications, screenshots, and Discord while the launcher is open"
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
				SettingsHairline()
				SettingsActionRow(
					title: "Download finished",
					detail:
						"Shows a notification when a game download completes while the launcher is in the background."
				) {
					SettingsToggle(
						"Download finished",
						isOn: $settings.notifiesWhenDownloadFinishes
					)
				}
				if reminders.isAccessDenied || downloadNotifier.isAccessDenied {
					SettingsHairline()
					SettingsStatusRow(
						label: "Notifications are off for Arknights Client",
						actionTitle: "Open System Settings",
						action: reminders.openSystemNotificationSettings
					)
				}
			}

			ScreenshotsSettingsPanel(
				settings: settings, screenshots: screenshots,
				openNotificationSettings: reminders.openSystemNotificationSettings)

			SettingsPanel(verbatimTitle: "Discord") {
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
