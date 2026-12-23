// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import SwiftUI

struct GameBatterySaverSettingsPanel: View {
	@Bindable var preferences: ArknightsPreferences
	/// Battery Saver locks while a game runs.
	let isLocked: Bool

	private var usesOverride: Bool { !preferences.launchOptions.usesGameSettings }

	var body: some View {
		SettingsPanel(title: "Battery Saver") {
			SettingsActionRow(
				title: "Battery Saver mode",
				detail:
					"Applies whenever it is on. Caps the frame rate, turns off Game Mode, and lowers Rendering when the override is on."
			) {
				SettingsToggle(
					"Battery Saver mode",
					isOn: $preferences.batterySaverEnabled
				)
				.disabled(isLocked)
			}
			if preferences.batterySaverEnabled {
				SettingsHairline()
				SettingsActionRow(
					title: "Battery Saver frame rate limit",
					detail: frameRateLimitDetail
				) {
					AdaptiveSegmentedControl(
						selection: $preferences.batterySaverFrameRateLimit,
						options: GameFrameRateLimit.batterySaverChoices,
						isDisabled: isLocked
					) { limit in
						Text(limit.displayName)
					}
				}
			}
		}
	}

	private var frameRateLimitDetail: LocalizedStringResource {
		usesOverride
			? "Caps the frame rate at this limit or at Frame rate limit, whichever is lower."
			: "Caps the frame rate at this limit. Frame rate limit does not apply while the override is off."
	}
}
