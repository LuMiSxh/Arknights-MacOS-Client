// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsGameInstallation
import SwiftUI

struct EndfieldInstallationSettingsPage: View {
	let installation: EndfieldInstallationController
	let isLocked: Bool
	let isSupported: Bool
	@Environment(\.launcherTheme) private var theme

	var body: some View {
		SettingsPage(
			title: "Installation",
			subtitle: "Manage the Gryphline Global Arknights: Endfield installation folder."
		) {
			SettingsPanel(title: "Canary status", tone: .warning) {
				SettingsFootnote(
					isSupported
						? "Arknights: Endfield runs on the ARM64 Vulkan runtime (KosmicKrisp) and is currently in Canary testing."
						: "Arknights: Endfield requires macOS 26.5 or later on Apple Silicon with the ARM64 runtime."
				)
			}

			SettingsPanel(title: "Server") {
				SettingsActionRow(
					title: "Distribution server",
					detail:
						"Each server keeps its own game folder and download endpoints. \(installation.server.publisherName) publishes \(installation.server.displayName)."
				) {
					Picker(
						"Distribution server",
						selection: Binding(
							get: { installation.server },
							set: { installation.selectServer($0) }
						)
					) {
						ForEach(EndfieldServer.allCases) { server in
							Text(server.displayName).tag(server)
						}
					}
					.labelsHidden()
					.pickerStyle(.menu)
					.disabled(isLocked)
				}
			}

			SettingsPanel(title: "Location") {
				SettingsActionRow(
					title: "Game files",
					detail: locationDetail
				) {
					HStack(spacing: LauncherTokens.Spacing.control) {
						CapsuleActionButton(
							title: "Show in Finder",
							systemImage: "folder",
							tone: .neutral,
							presentation: .compact
						) {
							NSWorkspace.shared.activateFileViewerSelecting([
								installation.installDirectory
							])
						}
						.disabled(
							!FileManager.default.fileExists(
								atPath: installation.installDirectory.path))

						CapsuleActionButton(
							title: "Change…",
							systemImage: "folder.badge.gearshape",
							tone: .neutral,
							presentation: .compact
						) {
							chooseFolder()
						}
						.disabled(isLocked)
					}
				}
			}
		}
	}

	private var locationDetail: String {
		let status: String
		if let version = installation.installedVersion {
			status = "Installed (Version \(version))"
		} else if installation.isInstalled {
			status = "Installed"
		} else {
			status = "Not installed"
		}
		return "\(installation.installDirectory.path) — \(status)"
	}

	private func chooseFolder() {
		let panel = NSOpenPanel()
		panel.title = "Choose Arknights: Endfield folder"
		panel.prompt = "Choose"
		panel.canChooseDirectories = true
		panel.canChooseFiles = false
		panel.canCreateDirectories = true
		panel.allowsMultipleSelection = false
		guard panel.runModal() == .OK, let selected = panel.url else { return }
		installation.setInstallDirectory(selected)
	}
}
