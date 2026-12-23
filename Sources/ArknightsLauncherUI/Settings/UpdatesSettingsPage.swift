// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import ArknightsGameInstallation
import SwiftUI

struct UpdatesSettingsPage: View {
	@Bindable var settings: LauncherPreferencesController
	let communication: LauncherCommunicationController
	let lifecycle: LauncherLifecycleStore
	let appVersion: String
	let buildProfile: AppBuildProfile = .current
	private static let announcementsTitle: LocalizedStringResource = "Announcements"
	let actions: any LauncherUpdateActions
	let checkLauncherUpdates: () -> Void

	var body: some View {
		SettingsPage(
			title: "Updates",
			subtitle: "Keep the launcher and the game up to date"
		) {
			if buildProfile.allowsAutomaticUpdates {
				SettingsPanel(title: "Release channel") {
					SettingsActionRow(
						title: "Update channel",
						detail:
							"Canary gets early builds that may have bugs. Switching to Stable never downgrades."
					) {
						AdaptiveSegmentedControl(
							selection: $settings.updateChannel,
							options: UpdateChannel.allCases
						) { channel in
							Text(channelTitle(channel))
						}
					}
				}
			} else {
				SettingsPanel(title: "Development build") {
					SettingsActionRow(
						title: "Automatic launcher updates are disabled",
						detail:
							"Development builds use an isolated data folder and never replace themselves from the release feed. Download newer test builds directly when shared."
					) {
						DevelopmentBuildBadge()
					}
				}
			}
			SettingsPanel(
				title: "Automatic checks"
			) {
				if buildProfile.allowsAutomaticUpdates {
					UpdateSettingsRow(
						title: "Launcher updates",
						explanation:
							"Checks for new launcher versions automatically. Turning it on checks now.",
						status: launcherStatusText,
						isEnabled: $settings.automaticallyChecksLauncherUpdates,
						isChecking: communication.isCheckingLauncherUpdates,
						isDisabled: !communication.canOpenLauncherUpdate,
						check: checkLauncherUpdates
					)
					SettingsHairline()
				}
				UpdateSettingsRow(
					title: "Game updates",
					explanation:
						"Checks for new game versions automatically. Turning it on checks now.",
					status: gameStatusText,
					isEnabled: $settings.automaticallyChecksGameUpdates,
					isChecking: lifecycle.state.refresh.isChecking,
					isDisabled: lifecycle.state.refresh.isChecking
						|| !lifecycle.canBeginExclusiveActivity,
					check: actions.checkGameUpdates
				)
				if let activityLockReason {
					SettingsFootnote(activityLockReason)
				}
			}

			SettingsPanel(
				title: "Project news"
			) {
				SettingsActionRow(
					title: Self.announcementsTitle,
					detail: announcementsDetail
				) {
					SettingsToggle(
						Self.announcementsTitle,
						isOn: $settings.announcementsEnabled,
					)
					.disabled(isAnnouncementsLocked)
				}
			}
		}
	}

	private var isAnnouncementsLocked: Bool {
		lifecycle.activity == .maintaining(.migratingStorage)
	}

	private var announcementsDetail: LocalizedStringResource? {
		isAnnouncementsLocked
			? lifecycle.activity.lockReason
			: "Shows each project announcement once in the launcher."
	}

	private var activityLockReason: LocalizedStringResource? {
		lifecycle.canBeginExclusiveActivity ? nil : lifecycle.activity.lockReason
	}

	private func channelTitle(_ channel: UpdateChannel) -> LocalizedStringResource {
		switch channel {
		case .stable: "Stable"
		case .canary: "Canary"
		}
	}

	private var launcherStatusText: LocalizedStringResource {
		if communication.isCheckingLauncherUpdates {
			return "Checking…"
		}
		if communication.launcherUpdateVersion != nil {
			return "Update available"
		}
		return "Version \(appVersion)"
	}

	private var readiness: LauncherReadinessState { lifecycle.state.readiness }

	private var versionText: LocalizedStringResource {
		(readiness.installPresence.installedVersion ?? readiness.configuration?.gameLatestVersion)
			.map {
				"Version \($0)"
			} ?? "—"
	}

	private var gameStatusText: LocalizedStringResource {
		if lifecycle.state.refresh.isChecking {
			return "Checking…"
		}
		if readiness.isGameUpdateAvailable {
			return "Update available"
		}
		return versionText
	}
}
