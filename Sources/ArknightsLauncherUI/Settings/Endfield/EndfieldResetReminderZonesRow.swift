// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsGameInstallation
import SwiftUI

/// Selects which Arknights: Endfield daily reset timezones schedule macOS notifications.
struct EndfieldResetReminderZonesRow: View {
	@Bindable var preferences: EndfieldPreferences

	var body: some View {
		SettingsActionRow(
			title: "Endfield reset zones",
			detail:
				"Schedules daily 04:00 server-time notifications for the selected Endfield server timezones."
		) {
			Menu(selectionSummary) {
				ForEach(EndfieldResetZone.allCases) { zone in
					Button {
						toggle(zone)
					} label: {
						if preferences.resetReminderZones.contains(zone) {
							Label(zone.displayName, systemImage: "checkmark")
						} else {
							Text(zone.displayName)
						}
					}
				}
			}
			.menuStyle(.borderlessButton)
			.fixedSize()
		}
	}

	private var selectionSummary: String {
		if preferences.resetReminderZones.isEmpty { return "None" }
		return preferences.resetReminderZones.map(\.displayName).joined(separator: ", ")
	}

	private func toggle(_ zone: EndfieldResetZone) {
		if let index = preferences.resetReminderZones.firstIndex(of: zone) {
			preferences.resetReminderZones.remove(at: index)
		} else {
			preferences.resetReminderZones.append(zone)
		}
	}
}
