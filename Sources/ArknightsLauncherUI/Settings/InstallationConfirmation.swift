// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import SwiftUI

/// Environment and settings actions that ask for confirmation first.
enum InstallationConfirmation {
	case rebuildEnvironment, resetSettings, deleteEnvironment
	case uninstallGame(GameRegion)

	static let rebuildDetail: LocalizedStringResource =
		"Next launch takes longer. Game files and logins stay."
	static let settingsResetDetail: LocalizedStringResource =
		"Puts every launcher setting back to its default. Game files, the install location, and the server stay."

	var title: LocalizedStringResource {
		switch self {
		case .rebuildEnvironment: "Rebuild the Game Environment?"
		case .resetSettings: "Reset All Launcher Settings?"
		case .deleteEnvironment: "Delete the Game Environment?"
		case .uninstallGame(let region):
			LocalizedStringResource(
				"Uninstall Arknights for \(region.displayName)?",
				comment: "Uninstall confirmation title: %1$@ is the server name (e.g. 'Global')."
			)
		}
	}

	var confirmTitle: LocalizedStringResource {
		switch self {
		case .rebuildEnvironment: "Rebuild Environment"
		case .resetSettings: "Reset Settings"
		case .deleteEnvironment: "Delete Environment"
		case .uninstallGame: "Move Game to Trash"
		}
	}

	var message: LocalizedStringResource {
		switch self {
		case .rebuildEnvironment: Self.rebuildDetail
		case .resetSettings: Self.settingsResetDetail
		case .deleteEnvironment:
			"This signs you out of every login saved in the sign-in window. Game files are untouched."
		case .uninstallGame: "The launcher stays installed."
		}
	}

	var tone: CapsuleActionTone {
		switch self {
		case .rebuildEnvironment: .warning
		case .resetSettings, .deleteEnvironment, .uninstallGame: .danger
		}
	}

	func perform(game: (any ActiveGameContext)?, actions: any LauncherSettingsActions) {
		switch self {
		case .rebuildEnvironment: game?.rebuildGameEnvironment()
		case .resetSettings: actions.resetAllLauncherSettings()
		case .deleteEnvironment: game?.deleteGameEnvironment()
		case .uninstallGame: actions.uninstallGame()
		}
	}
}

/// A row whose button opens the confirmation dialog for `confirming`, toned by that action.
struct InstallationConfirmationRow: View {
	let title: LocalizedStringResource
	let detail: LocalizedStringResource
	var help: LocalizedStringResource?
	let buttonTitle: LocalizedStringResource
	let systemImage: String
	let isDisabled: Bool
	let confirming: InstallationConfirmation
	@Binding var confirmation: InstallationConfirmation?

	var body: some View {
		SettingsActionRow(title: title, detail: detail, help: help) {
			CapsuleActionButton(
				title: buttonTitle,
				systemImage: systemImage,
				tone: confirming.tone,
				role: .destructive
			) {
				confirmation = confirming
			}
			.disabled(isDisabled)
		}
	}
}

extension View {
	/// Shows the dialog for `confirmation` and runs its action when the user confirms.
	func installationConfirmation(
		_ confirmation: Binding<InstallationConfirmation?>,
		game: (any ActiveGameContext)?,
		actions: any LauncherSettingsActions
	) -> some View {
		confirmationDialog(
			confirmation.wrappedValue?.title ?? "",
			isPresented: Binding(
				get: { confirmation.wrappedValue != nil },
				set: { isPresented in
					if !isPresented { confirmation.wrappedValue = nil }
				}
			),
			titleVisibility: .visible
		) {
			Button(confirmation.wrappedValue?.confirmTitle ?? "", role: .destructive) {
				if let request = confirmation.wrappedValue {
					request.perform(game: game, actions: actions)
				}
			}
			Button("Cancel", role: .cancel) {}
				.keyboardShortcut(.defaultAction)
		} message: {
			Text(confirmation.wrappedValue?.message ?? "")
		}
	}
}

/// The repair question. Settings and the failure window ask it, so both share these strings.
enum RepairGameConfirmation {
	static let title: LocalizedStringResource = "Repair game files?"
	static let message: LocalizedStringResource =
		"Every game file for this server will be checked. Missing or damaged files will be downloaded again and may use substantial data. Launcher settings and the game environment stay as they are."
	static let confirmTitle: LocalizedStringResource = "Start Repair"
}

extension View {
	/// Asks before a repair starts. `cancel` runs only when the user chooses **Cancel**.
	func repairGameConfirmation(
		_ isPresented: Binding<Bool>,
		confirm: @escaping @MainActor () -> Void,
		cancel: @escaping @MainActor () -> Void
	) -> some View {
		confirmationDialog(
			RepairGameConfirmation.title,
			isPresented: isPresented,
			titleVisibility: .visible
		) {
			Button(RepairGameConfirmation.confirmTitle, action: confirm)
			Button("Cancel", role: .cancel, action: cancel)
				.keyboardShortcut(.defaultAction)
		} message: {
			Text(RepairGameConfirmation.message)
		}
	}
}
