// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import SwiftUI

// Adds the plain-language consequence that Settings tooltips cannot teach during setup.
struct OnboardingToggleRow: View {
	let title: LocalizedStringResource
	let detail: LocalizedStringResource
	@Binding var isOn: Bool

	var body: some View {
		SettingsActionRow(title: title, detail: detail) {
			SettingsToggle(title, isOn: $isOn)
		}
	}
}
