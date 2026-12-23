// SPDX-License-Identifier: MPL-2.0

import SwiftUI

package struct SettingsToggle: View {
	let title: LocalizedStringResource
	@Binding var isOn: Bool
	/// Semantic override, such as `warning` for experimental switches.
	let tint: Color?
	@Environment(\.launcherTheme) private var theme
	@Environment(\.isEnabled) private var isEnabled

	package init(_ title: LocalizedStringResource, isOn: Binding<Bool>, tint: Color? = nil) {
		self.title = title
		_isOn = isOn
		self.tint = tint
	}

	package var body: some View {
		Toggle(isOn: $isOn) {
			Text(title)
		}
		.labelsHidden()
		.toggleStyle(.switch)
		.controlSize(.regular)
		.tint(
			(tint ?? theme.accentFill).opacity(
				isEnabled ? 1 : LauncherVisuals.Control.disabledForegroundOpacity))
	}
}

package struct SettingsSlider: View {
	@Binding var value: Double
	let range: ClosedRange<Double>
	let step: Double
	@Environment(\.launcherTheme) private var theme
	@Environment(\.isEnabled) private var isEnabled
	package let width: CGFloat

	package init(
		value: Binding<Double>,
		range: ClosedRange<Double>,
		step: Double,
		width: CGFloat
	) {
		self._value = value
		self.range = range
		self.step = step
		self.width = width
	}

	package var body: some View {
		Slider(value: $value, in: range, step: step)
			.tint(
				theme.accentFill.opacity(
					isEnabled ? 1 : LauncherVisuals.Control.disabledForegroundOpacity)
			)
			.frame(width: width)
			.keyboardFocusIndicator(in: Capsule())
	}
}
