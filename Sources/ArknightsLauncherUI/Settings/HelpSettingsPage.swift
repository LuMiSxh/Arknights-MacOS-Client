// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsGameInstallation
import ArknightsGameRuntime
import SwiftUI

struct HelpSettingsPage: View {
	@Bindable var settings: LauncherPreferencesController
	let actions: any LauncherDiagnosticsActions
	let maintenance: any LauncherSettingsActions
	let openProblemReport: () -> Void
	let game: (any ActiveGameContext)?
	let lifecycle: LauncherLifecycleStore
	let restartOnboarding: () -> Void
	@State private var confirmation: InstallationConfirmation?

	var body: some View {
		SettingsPage(
			title: "Help",
			subtitle: "Report problems and find solutions"
		) {
			SettingsPanel(title: "Report") {
				SettingsActionRow(
					title: "Problems on this Mac",
					detail:
						"Report problems with the launcher, the game start, graphics, sound, or the sign-in window. The report adds your launcher version, Mac chip, memory, and macOS version."
				) {
					CapsuleActionButton(
						title: "Report a Problem…", systemImage: "ladybug",
						tone: .neutral, presentation: .compact,
						action: reportLauncherProblem
					)
				}

				SettingsHairline()

				SettingsActionRow(
					title: "Diagnostics",
					detail:
						actions.isSavingDiagnostics
						? "Wait for the diagnostics to finish saving."
						: "Save the launcher and game logs with your display settings. Logs are redacted for your home folder and URL queries. Nothing is uploaded. Review the file before you share it."
				) {
					CapsuleActionButton(
						title: "Save…", systemImage: "square.and.arrow.down",
						tone: .neutral, presentation: .compact
					) {
						Task { await actions.saveDiagnostics() }
					}
					.disabled(actions.isSavingDiagnostics)
				}
			}

			SettingsPanel(title: "Get help") {
				SettingsActionRow(
					title: "Troubleshooting guide",
					detail:
						"Read solutions for common problems with installation, the game start, and display."
				) {
					CapsuleActionButton(
						title: "Open Guide", systemImage: "arrow.up.right.square",
						tone: .neutral, presentation: .compact
					) {
						NSWorkspace.shared.open(SupportLinks.troubleshootingGuide)
					}
				}

				SettingsHairline()

				if let game {
					SettingsActionRow(
						title: "Account and payment",
						detail:
							"Contact \(game.publisherName) for account, payment, or game-event problems."
					) {
						CapsuleActionButton(
							title: "Contact \(game.publisherName)…",
							systemImage: "arrow.up.right.square",
							tone: .neutral, presentation: .compact
						) {
							NSWorkspace.shared.open(game.publisherContactURL)
						}
					}

					SettingsHairline()
				}

				SettingsActionRow(
					title: "Contact the developer",
					detail:
						"Send a private message about testing, feedback, or a problem you do not want to report in public."
				) {
					CapsuleActionButton(
						title: "Contact…", systemImage: "envelope",
						tone: .neutral, presentation: .compact
					) {
						NSWorkspace.shared.open(SupportLinks.developerContact)
					}
				}
			}
			SettingsPanel(title: "Troubleshooting") {
				if let reason = lifecycle.activity.lockReason {
					SettingsFootnote(reason)
				}
				SettingsActionRow(
					title: "Setup assistant",
					detail: "Go through the first-run questions again."
				) {
					CapsuleActionButton(
						title: "Run Setup Again…", systemImage: "wand.and.stars",
						tone: .neutral, presentation: .compact,
						action: restartOnboarding
					)
					.disabled(lifecycle.activity.isGameActive)
				}
				SettingsHairline()
				SettingsActionRow(
					title: "Debug logging",
					detail:
						"Writes detailed launcher, Wine, and graphics logs. Wine and graphics logs start with the next game start. Logs grow quickly, so turn this off when you are done."
				) {
					SettingsToggle("Debug logging", isOn: $settings.debugLoggingEnabled)
				}
				if game != nil {
					SettingsHairline()
					InstallationDestructiveRow(
						title: "Rebuild game environment",
						detail: InstallationConfirmation.rebuildDetail,
						help:
							"Recreates the game environment. Your game files stay installed.",
						buttonTitle: "Rebuild…",
						systemImage: "arrow.triangle.2.circlepath",
						isDisabled: lifecycle.activity != .idle,
						confirming: .rebuildEnvironment,
						confirmation: $confirmation
					)
				}
			}

			DangerZonePanel {
				if let reason = lifecycle.activity.lockReason {
					SettingsFootnote(reason)
				}
				if game != nil {
					InstallationDestructiveRow(
						title: "Delete game environment",
						detail: "Signs you out of every sign-in provider. Game files stay.",
						help:
							"Deletes the game environment shared by this publisher’s servers.",
						buttonTitle: "Delete Environment…",
						systemImage: "trash",
						isDisabled: lifecycle.activity != .idle,
						confirming: .deleteEnvironment,
						confirmation: $confirmation
					)
					SettingsHairline()
				}
				InstallationDestructiveRow(
					title: "Reset launcher settings",
					detail: InstallationConfirmation.settingsResetDetail,
					buttonTitle: "Reset All Settings…",
					systemImage: "arrow.counterclockwise",
					isDisabled: lifecycle.activity.isGameActive || lifecycle.activity != .idle,
					confirming: .resetSettings,
					confirmation: $confirmation
				)
			}
		}
		.installationConfirmation($confirmation, game: game, actions: maintenance)
	}

	private func reportLauncherProblem() {
		openProblemReport()
	}
}
