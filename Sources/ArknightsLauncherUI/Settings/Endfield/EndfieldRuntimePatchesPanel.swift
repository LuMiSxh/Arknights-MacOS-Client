// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsGameInstallation
import SwiftUI

/// Runtime patches applicable to Arknights: Endfield on the ARM64 lane, including the
/// KosmicKrisp DLSS and Frame Generation patch-gate family.
struct EndfieldRuntimePatchesPanel: View {
	@Bindable var preferences: EndfieldPreferences
	let isLocked: Bool
	@State private var pendingTurnOff: RuntimePatch?
	@Environment(\.launcherTheme) private var theme

	private var patches: [RuntimePatch] {
		RuntimePatch.allCases.filter {
			$0.lanes.contains(.arm) && $0.games.contains(.endfield)
		}
	}

	var body: some View {
		SettingsPanel(title: "Runtime patches", tone: .warning) {
			SettingsFootnote(
				"Keep the default settings unless you know what a patch does. With DLSS enabled, you can still choose DLSS or FSR 3 in game."
			)
			ForEach(patches, id: \.self) { patch in
				SettingsActionRow(title: patch.label, detail: patch.detail) {
					SettingsToggle(
						patch.label, isOn: binding(for: patch), tint: theme.warning
					)
					.disabled(isLocked)
				}
			}
			SettingsActionRow(
				title: "Restore defaults",
				detail: "Turns every Endfield runtime patch back on."
			) {
				CapsuleActionButton(
					title: "Restore Defaults",
					systemImage: "arrow.counterclockwise",
					tone: .neutral,
					presentation: .compact
				) {
					preferences.disabledRuntimePatches = []
				}
				.disabled(isLocked || preferences.disabledRuntimePatches.isEmpty)
			}
		}
		.confirmationDialog(
			pendingTurnOff.map { "Turn Off \($0.label)?" } ?? "",
			isPresented: Binding(
				get: { pendingTurnOff != nil },
				set: { if !$0 { pendingTurnOff = nil } }
			),
			titleVisibility: .visible,
			presenting: pendingTurnOff
		) { patch in
			Button("Turn Off \(patch.label)", role: .destructive) {
				preferences.disabledRuntimePatches.insert(patch)
			}
			Button("Cancel", role: .cancel) {}
		} message: { _ in
			Text(
				"The game may break or lose DLSS and Frame Generation. To undo this, turn the patch back on here or choose Restore Defaults."
			)
		}
	}

	private func binding(for patch: RuntimePatch) -> Binding<Bool> {
		Binding(
			get: { !preferences.disabledRuntimePatches.contains(patch) },
			set: { isOn in
				if isOn {
					preferences.disabledRuntimePatches.remove(patch)
				} else {
					pendingTurnOff = patch
				}
			}
		)
	}
}
