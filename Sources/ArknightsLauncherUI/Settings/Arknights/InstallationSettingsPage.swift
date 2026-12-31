// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import ArknightsGameInstallation
import SwiftUI

struct InstallationSettingsPage: View {
	@Environment(\.launcherTheme) var theme

	let installation: InstallationController
	let game: ArknightsGame
	let lifecycle: LauncherLifecycleStore
	let actions: any LauncherInstallationActions
	let maintenance: any LauncherSettingsActions
	@State private var confirmation: InstallationConfirmation?
	@State private var isConfirmingRepair = false

	var body: some View {
		SettingsPage(
			title: "Installation",
			subtitle: "Choose a server and manage its game files"
		) {
			if let reason = lifecycle.activity.lockReason {
				SettingsLockBanner(reason: reason)
			}

			SettingsPanel(title: "Server") {
				SettingsActionRow(
					title: "Server",
					detail: "Each server keeps its own game files and updates."
				) {
					GlassMenuPicker(
						selection: regionBinding,
						options: GameRegion.allCases.map {
							($0, $0.displayName)
						},
						isDisabled: lifecycle.activity != .idle
					)
				}
			}

			SettingsPanel(
				title: "Location"
			) {
				SettingsActionRow(
					title: "Game files",
					verbatimDetail: gameFilesDetail
				) {
					ExternalLinkButton(
						title: "Show in Finder",
						action: installation.revealInstallDirectory
					)
					.disabled(!installation.isInstalled)
					.help("Show game files in Finder")
					InstallLocationMenu(
						isDisabled: !installation.canModifyGameFiles,
						chooseNewLocation: actions.chooseInstallDirectory,
						locateExistingInstallation: actions.locateExistingInstallation
					)
				}
				if isKnownNotInstalled {
					SettingsFootnote("Install the game to show its files in Finder.")
				}
			}

			SettingsPanel(
				title: "Maintenance"
			) {
				SettingsActionRow(
					title: "Repair",
					detail: "Check the game files and download anything missing or damaged again."
				) {
					CapsuleActionButton(
						title: "Repair",
						systemImage: "wrench.and.screwdriver",
						tone: .warning,
						action: { isConfirmingRepair = true }
					)
					.disabled(!installation.isInstalled || !installation.canInstall)
				}
				SettingsActionRow(
					title: "Verify Files",
					detail: "Check the game files against the manifest. Nothing is changed."
				) {
					CapsuleActionButton(
						title: "Verify Files",
						systemImage: "checkmark.shield",
						tone: .neutral,
						action: actions.verifyGameFiles
					)
					.disabled(!installation.isInstalled || !installation.canInstall)
				}
				if installation.isInstalled, let verification = installation.fileVerification {
					SettingsActionRow(title: verificationSummary(verification)) {
						if !verification.damagedPaths.isEmpty {
							CapsuleActionButton(
								title: "Repair",
								systemImage: "wrench.and.screwdriver",
								tone: .warning,
								action: { isConfirmingRepair = true }
							)
							.disabled(!installation.canInstall)
						}
					}
				}
				if isKnownNotInstalled {
					SettingsFootnote("Install the game before you verify or repair it.")
				}
			}
			.repairGameConfirmation(
				$isConfirmingRepair, confirm: actions.repairGame, cancel: {}
			)

			DangerZonePanel {
				InstallationConfirmationRow(
					title: "Uninstall game",
					detail: LocalizedStringResource(
						"Move the game files for \(installation.region.displayName) to the Trash.",
						comment: "%1$@ is the server name (e.g. 'Global')."
					),
					buttonTitle: "Uninstall Game…",
					systemImage: "trash",
					isDisabled: !installation.canUninstallGame,
					confirming: .uninstallGame(installation.region),
					confirmation: $confirmation
				)
				if isKnownNotInstalled && !installation.hasPartialDownload {
					SettingsFootnote("Install the game before you uninstall it.")
				}
			}
			.installationConfirmation($confirmation, game: game, actions: maintenance)
		}
	}

	private var isKnownNotInstalled: Bool {
		!installation.isAwaitingInstalledState && !installation.isInstalled
	}

	private var regionBinding: Binding<GameRegion> {
		Binding(
			get: { installation.region },
			set: { region in actions.selectRegion(region) }
		)
	}

	/// The install folder, then the static state. Live progress stays in the operation strip.
	private var gameFilesDetail: String {
		let path = (installation.installDirectory.path(percentEncoded: false) as NSString)
			.abbreviatingWithTildeInPath
		return "\(path) · \(gameFilesStatus)"
	}

	private func verificationSummary(
		_ verification: GameFileVerification
	) -> LocalizedStringResource {
		switch verification.damagedPaths.count {
		case 0: "All files are intact."
		case 1: "1 file is damaged or missing."
		case let count: "\(count) files are damaged or missing."
		}
	}

	private var gameFilesStatus: String {
		if case .installing(_, .verifying) = lifecycle.activity {
			return String(localized: "Verifying files…")
		}
		if installation.isDownloading { return String(localized: "Downloading") }
		if installation.isAwaitingInstalledState { return String(localized: "Checking…") }
		return LauncherDownloadProgressPresentation.gameStatus(
			isDownloading: false,
			progress: nil,
			isInstalled: installation.isInstalled,
			hasPartialDownload: installation.hasPartialDownload
		)
	}
}
