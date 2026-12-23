// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import ArknightsLauncherServices
import SwiftUI

/// Modal offered by packaged development builds on first launch and after updating to a newer dev
/// build so testers can copy settings and link existing games without touching their stable app.
struct DevDataImportSheet: View {
	let summary: DevDataImportSummary
	let isUpgradePrompt: Bool
	let isImporting: Bool
	let errorMessage: String?
	let onImport: (DevDataImportOptions) -> Void
	let onSkip: () -> Void

	@Environment(\.launcherTheme) private var theme
	@State private var options: DevDataImportOptions

	init(
		summary: DevDataImportSummary,
		isUpgradePrompt: Bool,
		isImporting: Bool,
		errorMessage: String?,
		onImport: @escaping (DevDataImportOptions) -> Void,
		onSkip: @escaping () -> Void
	) {
		self.summary = summary
		self.isUpgradePrompt = isUpgradePrompt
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
			title: isUpgradePrompt
				? "Sync from Arknights Client"
				: "Import from Arknights Client",
			width: LauncherTokens.Layout.popupWidth,
			height: LauncherTokens.Layout.popupDefaultHeight
		) {
			VStack(alignment: .leading, spacing: LauncherTokens.Spacing.panel) {
				Text(
					"This development build keeps its own preferences and data folder. You can copy your settings and link existing game folders without modifying your stable Arknights Client installation."
				)
				.foregroundStyle(theme.textSecondary)

				SettingsPanel(title: "Data to import") {
					if summary.hasStablePreferences {
						SettingsActionRow(
							title: "Preferences and setup",
							detail: "Copies launcher settings, selected server, and setup progress."
						) {
							SettingsToggle(
								"Preferences and setup",
								isOn: $options.copyPreferences
							)
						}
					}

					if !summary.linkedGameRegions.isEmpty {
						if summary.hasStablePreferences { SettingsHairline() }
						SettingsActionRow(
							title: "Link installed game folders",
							verbatimDetail: linkedGamesDetail
						) {
							SettingsToggle(
								"Link installed game folders",
								isOn: $options.linkInstalledGames
							)
						}
					}

					if summary.hasStableArtworkOrPlaytime {
						if summary.hasStablePreferences || !summary.linkedGameRegions.isEmpty {
							SettingsHairline()
						}
						SettingsActionRow(
							title: "Artwork and playtime",
							detail: "Copies custom artwork, theme cache, and playtime history."
						) {
							SettingsToggle(
								"Artwork and playtime",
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
							title: "Clone runtimes and game environments",
							detail:
								"Creates an isolated APFS copy of installed runtimes and game environments using minimal extra disk space."
						) {
							SettingsToggle(
								"Clone runtimes and game environments",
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
				title: isImporting ? "Importing…" : "Import and Relaunch",
				systemImage: "square.and.arrow.down",
				tone: .accent,
				action: { onImport(options) }
			)
			.disabled(isImporting || !options.hasAnySelection)
			.keyboardShortcut(.defaultAction)

			CapsuleActionButton(
				title: isUpgradePrompt ? "Keep Current Data" : "Start Fresh",
				tone: .neutral,
				action: onSkip
			)
			.disabled(isImporting)
		}
	}

	private var linkedGamesDetail: String {
		let names = summary.linkedGameRegions.map(\.displayName).joined(separator: ", ")
		return String(
			localized: "Reuses existing game folders without copying game files: \(names).",
			comment: "%1$@ is a comma-separated list of server names (e.g. 'Global, China')."
		)
	}
}
