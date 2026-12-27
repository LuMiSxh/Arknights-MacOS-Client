// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import ArknightsGameInstallation
import ArknightsGameRuntime
import Foundation
import SwiftUI

// The one step that downloads: the runtime the launcher chose, then the game files location, then
// Rosetta 2 for the x86_64 runtime. The server is already chosen, so the page names it before
// anything downloads.
struct OnboardingInstallView: View {
	let installation: InstallationController
	let lifecycle: LauncherLifecycleStore
	let runtimeSelection: RuntimeSelectionController
	let intelTranslationState: IntelTranslationState
	let rosettaInstallationState: RosettaInstallationState
	let chooseInstallDirectory: () -> Void
	let locateExistingInstallation: () -> Void
	let retryIntelTranslation: () -> Void
	let installRosetta: () -> Void

	var body: some View {
		OnboardingPage(
			step: .install,
			subtitle: LocalizedStringResource(
				"Set up the runtime and game files for \(installation.region.displayName) from \(installation.region.publisherName)",
				comment:
					"Install step subtitle: %1$@ is the server name (e.g. 'Global'), %2$@ is the publisher name (e.g. 'Yostar')."
			)
		) {
			SettingsPanel(title: "Runtime") {
				SettingsActionRow(
					verbatimTitle: lane == .x86
						? "x86_64" : String(localized: "ARM64 (Apple Silicon)"),
					verbatimDetail: laneDetail(lane)
				) {
					EmptyView()
				}
			}

			QuietLink(title: "About game runtimes", destination: SupportLinks.runtimeGuide)
				.font(.callout)
				.padding(.horizontal, LauncherTokens.Spacing.panel)

			if runtimeSelection.isInstalling {
				RuntimeProgressPanel(controller: runtimeSelection)
			}

			if let failure = runtimeSelection.failure {
				InlineFailureView(message: failure.message, code: failure.code)
					.padding(.horizontal, LauncherTokens.Spacing.panel)
			}

			OnboardingGameFilesPanel(
				installation: installation,
				lifecycle: lifecycle,
				chooseInstallDirectory: chooseInstallDirectory,
				locateExistingInstallation: locateExistingInstallation
			)

			if lane == .x86 {
				OnboardingRosettaPanel(
					intelTranslationState: intelTranslationState,
					rosettaInstallationState: rosettaInstallationState,
					rosettaFailureCode: lifecycle.state.presentation.failure.flatMap {
						$0.context.operation == .rosettaInstallation ? $0.code : nil
					},
					retryIntelTranslation: retryIntelTranslation,
					installRosetta: installRosetta
				)
			}
		}
	}

	private var lane: RuntimeLane { runtimeSelection.selectedLane }

	private func laneDetail(_ lane: RuntimeLane) -> String {
		"\(lane.summary) \(laneInfo(lane))"
	}

	private func laneInfo(_ lane: RuntimeLane) -> String {
		var parts: [String] = []
		let state = runtimeSelection.state(for: lane)
		switch state {
		case .notInstalled: parts.append(String(localized: "Not installed"))
		case .outdated(let installed):
			parts.append(String(localized: "Installed, version \(installed)"))
		case .current:
			parts.append(
				String(
					localized:
						"Installed, version \(runtimeSelection.installedVersion(for: lane) ?? "")"
				))
		}
		guard let pin = runtimeSelection.pinnedRuntime(for: lane) else {
			return parts.joined(separator: " · ")
		}
		switch state {
		case .notInstalled: parts.append(String(localized: "Version \(pin.version)"))
		case .outdated:
			parts.append(
				String(
					localized: "Updates to \(pin.version)",
					comment: "%1$@ is the new runtime version (e.g. 'Updates to 1.1.0')."
				))
		case .current: break
		}
		if state != .current {
			parts.append(
				String(
					localized:
						"\(DownloadProgressFormatting.byteCount(Int64(pin.sizeBytes))) download",
					comment: "%1$@ is the formatted download size (e.g. '120 MB download')."
				)
			)
		}
		parts.append(
			String(
				localized: "Requires \(pin.minimumMacOS.macOSDisplayName) or later",
				comment: "%1$@ is the minimum macOS version (e.g. 'Requires macOS 26.5 or later')."
			))
		return parts.joined(separator: " · ")
	}
}

// Only this leaf reads the per-tick runtime progress, so the setup step does not re-render on
// every update.
private struct RuntimeProgressPanel: View {
	let controller: RuntimeSelectionController
	@Environment(\.launcherTheme) private var theme

	var body: some View {
		SettingsPanel(
			title: LocalizedStringResource(
				"onboarding.panel.download",
				defaultValue: "Download",
				comment: "Section heading in Setup for the runtime download progress panel."
			)
		) {
			VStack(alignment: .leading, spacing: LauncherTokens.Spacing.content) {
				Text(title)
					.fontWeight(.medium)
				if let fraction = controller.installFraction {
					ProgressView(value: fraction)
						.tint(theme.accentFill)
				} else {
					ProgressView()
						.controlSize(.small)
				}
				if let detail {
					Text(detail)
						.font(.caption.monospacedDigit())
						.foregroundStyle(theme.textSecondary)
				}
			}
			.padding(.vertical, LauncherTokens.Spacing.compact)
		}
	}

	private var title: String {
		guard let progress = controller.installProgress else {
			return String(localized: "Preparing runtime…")
		}
		return switch progress.phase {
		case .downloading: String(localized: "Downloading runtime…")
		case .extracting: String(localized: "Extracting runtime…")
		case .validating: String(localized: "Verifying runtime…")
		case .installing: String(localized: "Installing runtime…")
		}
	}

	private var detail: String? {
		guard let progress = controller.installProgress, progress.phase == .downloading,
			progress.totalBytes > 0
		else { return nil }
		return DownloadProgressFormatting.transferSummary(
			downloadedBytes: progress.downloadedBytes,
			totalBytes: progress.totalBytes
		)
	}
}
