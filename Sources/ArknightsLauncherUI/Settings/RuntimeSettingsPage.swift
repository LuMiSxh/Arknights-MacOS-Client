// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import ArknightsGameRuntime
import SwiftUI

struct RuntimeSettingsPage<GamePanels: View>: View {
	@Environment(\.launcherTheme) var theme
	let runtimeSelection: RuntimeSelectionController
	let intelTranslation: IntelTranslationController
	let lifecycle: LauncherLifecycleStore
	let actions: any LauncherInstallationActions
	@ViewBuilder let gamePanels: GamePanels
	@State var pendingRuntimeChoice: RuntimeLaneChoice?
	@State var isRemoveRuntimeConfirmationPresented = false
	@State var isRemoveSelectedRuntimeConfirmationPresented = false
	@State var isShowingTechnicalDetails = false
	@Environment(\.accessibilityReduceMotion) var reduceMotion

	var runtime: InstalledRuntimeDetails? { runtimeSelection.installedRuntime }

	var body: some View {
		SettingsPage(
			title: "Runtime",
			subtitle: "See the active runtime and manage its files"
		) {
			if lifecycle.activity.isGameActive, let reason = lifecycle.activity.lockReason {
				SettingsLockBanner(reason: reason)
			}
			activeRuntimePanel
			detailsPanel
			maintenancePanel
			gamePanels
			removeRuntimePanel
		}
		.confirmationDialog(
			runtimeSwitchDialogTitle,
			isPresented: Binding(
				get: { pendingRuntimeChoice != nil },
				set: { if !$0 { pendingRuntimeChoice = nil } }
			),
			titleVisibility: .visible
		) {
			Button(runtimeSwitchButtonTitle, role: .destructive, action: confirmRuntimeSwitch)
			Button("Cancel", role: .cancel) { pendingRuntimeChoice = nil }
				.keyboardShortcut(.defaultAction)
		} message: {
			Text(runtimeSwitchMessage)
		}
		.confirmationDialog(
			"Remove the \(runtimeOtherLane.shortLabel) runtime?",
			isPresented: $isRemoveRuntimeConfirmationPresented,
			titleVisibility: .visible
		) {
			Button("Remove Other Runtime", role: .destructive) {
				Task { _ = await actions.removeOtherRuntime() }
			}
			Button("Cancel", role: .cancel) {}
				.keyboardShortcut(.defaultAction)
		} message: {
			Text("Its game environment stays on disk. You can download the runtime again later.")
		}
		.confirmationDialog(
			"Remove the \(runtimeSelection.selectedLane.shortLabel) runtime?",
			isPresented: $isRemoveSelectedRuntimeConfirmationPresented,
			titleVisibility: .visible
		) {
			Button("Remove Runtime", role: .destructive) {
				Task { _ = await actions.removeSelectedRuntime() }
			}
			Button("Cancel", role: .cancel) {}
				.keyboardShortcut(.defaultAction)
		} message: {
			Text("The game environment stays. Set up the runtime again before you play.")
		}
	}
}
