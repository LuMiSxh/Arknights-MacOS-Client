// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import ArknightsLauncherServices
import SwiftUI

/// Modal offered by packaged development builds on first launch and after updating to a newer dev
/// build so testers can copy settings and link existing games without touching their stable app.
struct DevDataImportSheet: View {
	let summary: DevDataImportSummary
	let isImporting: Bool
	let errorMessage: String?
	let onImport: (DevDataImportOptions) -> Void
	let onSkip: () -> Void

	@Environment(\.launcherTheme) private var theme
	@State private var options: DevDataImportOptions

	init(
		summary: DevDataImportSummary,
		isImporting: Bool,
		errorMessage: String?,
		onImport: @escaping (DevDataImportOptions) -> Void,
		onSkip: @escaping () -> Void
	) {
		self.summary = summary
		self.isImporting = isImporting
		self.errorMessage = errorMessage
		self.onImport = onImport
		self.onSkip = onSkip
		_options = State(
			initialValue: DevDataImportOptions(
				copyPreferences: summary.hasStablePreferences,
				linkInstalledGames: !summary.linkedGameRegions.isEmpty,
				copyArtworkAndPlaytime: summary.hasStableArtworkOrPlaytime,
				cloneRuntimesAndEnvironments: summary.hasStableRuntimesOrEnvironments
			)
		)
	}

	var body: some View {
		ThemedModalView(
			verbatimTitle: "Import from Arknights Client",
			width: LauncherTokens.Layout.popupWidth,
			height: LauncherTokens.Layout.popupDefaultHeight
		) {
			VStack(alignment: .leading, spacing: LauncherTokens.Spacing.panel) {
				Text(
					verbatim:
						"This build keeps its own settings and data. Choose what to take from Arknights Client."
				)
				.foregroundStyle(theme.textSecondary)

				SettingsPanel(verbatimTitle: "Data to import") {
					if summary.hasStablePreferences {
						SettingsActionRow(
							verbatimTitle: "Settings",
							verbatimDetail: "Includes the selected server and finished setup."
						) {
							SettingsToggle(
								.developmentOnly("Settings"),
								isOn: $options.copyPreferences
							)
						}
					}

					if !summary.linkedGameRegions.isEmpty {
						if summary.hasStablePreferences { SettingsHairline() }
						SettingsActionRow(
							verbatimTitle: "Installed games",
							verbatimDetail: linkedGamesDetail
						) {
							SettingsToggle(
								.developmentOnly("Installed games"),
								isOn: $options.linkInstalledGames
							)
						}
					}

					if summary.hasStableArtworkOrPlaytime {
						if summary.hasStablePreferences || !summary.linkedGameRegions.isEmpty {
							SettingsHairline()
						}
						SettingsActionRow(verbatimTitle: "Artwork and playtime") {
							SettingsToggle(
								.developmentOnly("Artwork and playtime"),
								isOn: $options.copyArtworkAndPlaytime
							)
						}
					}

					if summary.hasStableRuntimesOrEnvironments {
						if summary.hasStablePreferences || !summary.linkedGameRegions.isEmpty
							|| summary.hasStableArtworkOrPlaytime
						{
							SettingsHairline()
						}
						SettingsActionRow(
							verbatimTitle: "Runtimes and game environments",
							verbatimDetail: "The copies take almost no extra disk space."
						) {
							SettingsToggle(
								.developmentOnly("Runtimes and game environments"),
								isOn: $options.cloneRuntimesAndEnvironments
							)
						}
					}
				}
				.disabled(isImporting)

				if let errorMessage {
					Text(errorMessage)
						.font(.caption)
						.foregroundStyle(theme.dangerText)
				}
			}
		} actions: {
			CapsuleActionButton(
				title: .developmentOnly(isImporting ? "Importing…" : "Import and Relaunch"),
				systemImage: "square.and.arrow.down",
				tone: .accent,
				action: { onImport(options) }
			)
			.disabled(isImporting || !options.hasAnySelection)
			.keyboardShortcut(.defaultAction)

			CapsuleActionButton(
				title: .developmentOnly("Don't Import"),
				tone: .neutral,
				action: onSkip
			)
			.disabled(isImporting)
		}
	}

	private var linkedGamesDetail: String {
		let names = summary.linkedGameRegions.map(\.displayName).joined(separator: ", ")
		return "Both apps use the same game files: \(names)."
	}
}
