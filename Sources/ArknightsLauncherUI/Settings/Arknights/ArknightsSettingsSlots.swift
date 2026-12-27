// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import ArknightsGameRuntime
import SwiftUI

/// The Arknights rows that sit in shell pages. Each takes a leading hairline when the shell
/// page places it after another row.
struct ArknightsServerCountdownRow: View {
	@Bindable var preferences: ArknightsPreferences

	var body: some View {
		SettingsHairline()
		SettingsActionRow(
			title: "Server time and reset countdown",
			detail: "Shows the server clock and the time until its next daily reset."
		) {
			SettingsToggle(
				"Server time and reset countdown",
				isOn: $preferences.showsServerResetCountdown,
			)
		}
	}
}

/// Chooses which installed servers get a daily reset reminder.
struct ArknightsResetReminderRegionsRow: View {
	let preferences: ArknightsPreferences
	let reminders: ResetReminderController

	private var regionsSummary: LocalizedStringResource {
		let selected = reminders.availableRegions.filter(preferences.resetReminderRegions.contains)
		switch selected.count {
		case 0:
			return LocalizedStringResource(
				"None",
				comment: "Summary shown when no servers are selected for daily reset reminders."
			)
		case 1: return selected[0].localizedDisplayName
		default: return "\(selected.count) servers"
		}
	}

	private func regionBinding(_ region: GameRegion) -> Binding<Bool> {
		Binding(
			get: { preferences.resetReminderRegions.contains(region) },
			set: { isOn in
				var regions = preferences.resetReminderRegions.filter { $0 != region }
				if isOn { regions.append(region) }
				preferences.resetReminderRegions = regions
			}
		)
	}

	var body: some View {
		SettingsHairline()
		SettingsActionRow(
			title: "Servers",
			detail: "Sets which installed servers get a reminder."
		) {
			GlassActionMenu(title: regionsSummary, systemImage: "server.rack") {
				ForEach(reminders.availableRegions) { region in
					Toggle(region.displayName, isOn: regionBinding(region))
				}
			}
			.accessibilityLabel("Servers")
		}
	}
}

/// The Arknights panels on the shared Runtime page.
struct ArknightsRuntimeSettingsPanels: View {
	let preferences: ArknightsPreferences
	let lane: RuntimeLane
	let isLocked: Bool

	var body: some View {
		GameCompatibilitySettingsPanel(preferences: preferences, isLocked: isLocked)
		RuntimePatchSettingsPanel(preferences: preferences, lane: lane, isLocked: isLocked)
	}
}
