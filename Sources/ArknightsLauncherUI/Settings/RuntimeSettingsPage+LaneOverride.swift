// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import ArknightsGameRuntime
import SwiftUI

/// What the user can pick in the Danger zone: the launcher's own choice, or one allowed lane.
enum RuntimeLaneChoice: Hashable {
	case automatic
	case lane(RuntimeLane)

	var override: RuntimeLane? {
		if case .lane(let lane) = self { lane } else { nil }
	}
}

extension RuntimeSettingsPage {
	/// The override picker. Lanes this macOS does not allow are not offered.
	var runtimeChoiceRow: some View {
		SettingsActionRow(
			title: "Runtime choice",
			detail:
				"The launcher picks the runtime for this Mac. Override it only to work around a problem."
		) {
			GlassMenuPicker(
				selection: runtimeChoiceBinding,
				options: runtimeChoices,
				isDisabled: runtimeChangesDisabled,
				isDestructive: true
			)
		}
	}

	private var runtimeChoices: [(value: RuntimeLaneChoice, title: String)] {
		[(.automatic, String(localized: "Automatic"))]
			+ RuntimeLane.allCases
			.filter { runtimeSelection.availableLanes.contains($0) }
			.map { (.lane($0), $0.title) }
	}

	private var runtimeChoiceBinding: Binding<RuntimeLaneChoice> {
		Binding(
			get: { runtimeSelection.laneOverride.map { .lane($0) } ?? .automatic },
			set: { choice in
				if effectiveLane(of: choice) != runtimeSelection.selectedLane,
					runtimeSelection.switchRequiresWarning
				{
					pendingRuntimeChoice = choice
				} else {
					applyRuntimeChoice(choice)
				}
			}
		)
	}

	private func effectiveLane(of choice: RuntimeLaneChoice) -> RuntimeLane {
		choice.override ?? runtimeSelection.access.defaultLane
	}

	/// Switches the selected lane at once. A lane that is not installed stays selected, and Home
	/// offers its setup; nothing downloads until the user asks for it.
	private func applyRuntimeChoice(_ choice: RuntimeLaneChoice) {
		_ = actions.selectRuntimeOverride(choice.override)
	}

	// MARK: - Switch confirmation

	private var pendingRuntimeLane: RuntimeLane? {
		pendingRuntimeChoice.map(effectiveLane(of:))
	}

	var runtimeSwitchDialogTitle: String {
		guard let lane = pendingRuntimeLane else { return RuntimeSwitchWarning.title }
		return lane == .arm
			? String(localized: "Switch to ARM64?")
			: String(localized: "Switch to x86_64?")
	}

	var runtimeSwitchButtonTitle: String { String(localized: "Switch") }

	var runtimeSwitchMessage: String {
		guard let lane = pendingRuntimeLane, let pin = runtimeSelection.pinnedRuntime(for: lane)
		else { return RuntimeSwitchWarning.message }
		return RuntimeSwitchWarning.message(for: pin)
	}

	func confirmRuntimeSwitch() {
		guard let choice = pendingRuntimeChoice else { return }
		pendingRuntimeChoice = nil
		applyRuntimeChoice(choice)
	}
}
