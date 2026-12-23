// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import ArknightsGameInstallation
import SwiftUI

/// The Location panel of the install step. It reads `installation.progress` itself, so the
/// ~10 Hz download ticks redraw this panel and not the whole onboarding page. Its Change… menu
/// matches Settings → Installation.
struct OnboardingGameFilesPanel: View {
	let installation: InstallationController
	let lifecycle: LauncherLifecycleStore
	let chooseInstallDirectory: () -> Void
	let locateExistingInstallation: () -> Void
	@Environment(\.launcherTheme) private var theme
	@State private var freeSpace: Int64?

	var body: some View {
		SettingsPanel(title: "Location") {
			VStack(alignment: .leading, spacing: LauncherTokens.Spacing.content) {
				SettingsActionRow(
					title: "Game files",
					verbatimDetail: (installation.installDirectory.path(percentEncoded: false)
						as NSString)
						.abbreviatingWithTildeInPath
				) {
					GlassActionMenu(
						title: "Change…",
						systemImage: "arrow.triangle.swap",
						isDisabled: !installation.canModifyGameFiles
					) {
						Button("Choose New Location…", action: chooseInstallDirectory)
						Button(
							"Locate Existing Installation…",
							action: locateExistingInstallation
						)
					}
				}

				HStack {
					VStack(alignment: .leading, spacing: LauncherTokens.Spacing.compact) {
						if isLoadingInstallationMetadata {
							SkeletonValue(width: 160, height: 16, pulses: true)
							SkeletonValue(width: 216, height: 16, pulses: true)
						} else {
							Text(installationTitle)
								.fontWeight(.medium)
							if let installationDetail {
								Text(installationDetail)
									.font(.callout)
									.foregroundStyle(theme.textSecondary)
							}
						}
					}
					Spacer()
					if installation.lifecycle.state.refresh.isChecking {
						ProgressView()
					} else if installation.isInstalled && !installation.isDownloading {
						Image(systemName: "checkmark.circle.fill")
							.foregroundStyle(theme.accentInk)
							.accessibilityHidden(true)
					}
				}

				if showsSpaceRequirement, let requiredBytes {
					SpaceRequirementRow(requiredBytes: requiredBytes, freeBytes: freeSpace)
				}

				if installation.isDownloading, let progress = installation.progress {
					ProgressView(value: progress.fraction)
						.tint(theme.accentFill)
						.accessibilityLabel(Text(installationTitle))
					Text(
						[progress.transferSummary, progress.transferStatus]
							.compactMap { $0 }.joined(separator: " · ")
					)
					.font(.caption.monospacedDigit())
					.foregroundStyle(theme.textSecondary)
				}

				if let failure = gameFailure {
					InlineFailureView(message: failure.message, code: failure.code)
				}

				if !installation.isInstalled && !installation.isDownloading {
					Text(
						"Download and Continue starts the download. Closing the launcher pauses it safely."
					)
					.font(.callout)
					.foregroundStyle(theme.textSecondary)
				}
			}
		}
		.task(id: installation.installDirectory) {
			freeSpace = await installation.freeSpace()
		}
	}

	// The Home failure sheet waits while setup is visible, so a download failure shows here.
	private var gameFailure: LauncherFailurePresentation? {
		lifecycle.state.presentation.failure.flatMap { $0.isGameDownloadFailure ? $0 : nil }
	}

	private var installationTitle: String {
		if installation.isDownloading { return lifecycle.state.presentation.status.message }
		if installation.isInstalled { return "Game already installed" }
		if installation.hasPartialDownload { return "Download paused" }
		return "Ready to install \(installation.region.displayName)"
	}

	private var requiredBytes: Int64? { installation.configuration?.requiredInstallBytes }

	private var showsSpaceRequirement: Bool {
		!installation.isInstalled && !installation.isDownloading && !installation.hasPartialDownload
			&& !isLoadingInstallationMetadata
	}

	private var installationDetail: String? {
		if installation.isDownloading {
			return isVerifying
				? "You can keep going while the game files are checked."
				: "You can keep going while the game downloads."
		}
		if installation.isInstalled {
			let version =
				installation.installedVersion ?? installation.configuration?.gameLatestVersion
				?? "—"
			return
				"Arknights \(version) is ready in \(installation.installDirectory.lastPathComponent)."
		}
		if installation.hasPartialDownload {
			return "Setup continues from where the download stopped."
		}
		return nil
	}

	private var isVerifying: Bool {
		lifecycle.state.presentation.status == .verifyingInstallation
			|| installation.progress?.isVerifying == true
	}

	private var isLoadingInstallationMetadata: Bool {
		installation.lifecycle.state.refresh.isChecking
			&& installation.configuration == nil
			&& !installation.isInstalled
			&& !installation.hasPartialDownload
			&& !installation.isDownloading
	}
}

/// The install size beside the free space on the target drive. It turns to a warning when the
/// drive cannot hold the game, before the download fails on it.
private struct SpaceRequirementRow: View {
	let requiredBytes: Int64
	let freeBytes: Int64?
	@Environment(\.launcherTheme) private var theme

	var body: some View {
		if isInsufficient {
			Label {
				Text(
					"\(summary). Free up space or choose a new location.",
					comment:
						"%1$@ is the disk space requirement summary (e.g. 'Needs 12 GB, 4 GB free')."
				)
			} icon: {
				Image(systemName: "exclamationmark.triangle.fill")
			}
			.font(.callout)
			.foregroundStyle(theme.dangerText)
		} else {
			Text(summary)
				.font(.callout)
				.foregroundStyle(theme.textSecondary)
		}
	}

	private var isInsufficient: Bool {
		freeBytes.map { $0 < requiredBytes } ?? false
	}

	private var summary: String {
		let required = DownloadProgressFormatting.byteCount(requiredBytes)
		guard let freeBytes else {
			return String(
				localized: "Needs about \(required)",
				comment: "%1$@ is the approximate required disk space (e.g. 'Needs about 12 GB')."
			)
		}
		let free = DownloadProgressFormatting.byteCount(freeBytes)
		return String(
			localized: "Needs \(required), \(free) free",
			comment:
				"Disk space check: %1$@ is space needed, %2$@ is available free space (e.g. 'Needs 12 GB, 40 GB free')."
		)
	}
}
