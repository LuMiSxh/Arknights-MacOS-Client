// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import ArknightsGameInstallation
import SwiftUI

struct OnboardingRegionView: View {
	@Bindable var installation: InstallationController
	@Environment(\.launcherTheme) private var theme
	let updateState: OnboardingUpdateState
	let requiredSchema: Int?
	let canSwitchRegion: Bool
	let selectRegion: @MainActor @Sendable (GameRegion) -> Void
	let retryUpdateCheck: () -> Void

	private static func regionAnswer(_ region: GameRegion) -> OnboardingAnswer<GameRegion> {
		OnboardingAnswer(
			value: region, title: region.localizedDisplayName,
			detail: region == .chinaBilibili ? "For Bilibili accounts." : nil, systemImage: "globe")
	}

	var body: some View {
		OnboardingPage(
			step: .server,
			subtitle: requiredSchema == nil
				? "Welcome to Arknights Client. Choose your server to begin setup."
				: "This version needs you to confirm setup once more. Your current settings are kept."
		) {
			if let requiredSchema {
				SettingsPanel(
					title: "Why setup is required",
					tone: .warning
				) {
					Text(Self.requiredSetupReason(schema: requiredSchema))
						.fixedSize(horizontal: false, vertical: true)
				}
			}

			if let updateBanner {
				SettingsPanel(title: "Launcher update", tone: .warning) {
					OnboardingStatusRow(
						title: updateBanner.title,
						detail: updateBanner.detail,
						systemImage: updateBanner.systemImage,
						tone: .warning
					) {
						if updateBanner.showsRetry {
							CapsuleActionButton(
								title: "Try Again",
								systemImage: "arrow.clockwise",
								tone: .accent,
								action: retryUpdateCheck
							)
						}
					}
				}
			}

			OnboardingQuestion(
				question: "Server",
				answers: GameRegion.allCases.map(Self.regionAnswer),
				selection: regionBinding,
				isDisabled: !canSwitchRegion
			)

			Text(
				"Arknights Client is an unofficial community launcher. Each server has its own game files and accounts, run by its publisher. Some servers use ACE Anti-Cheat, which may block or flag the game on a Mac."
			)
			.font(.callout)
			.foregroundStyle(theme.textSecondary)
			.fixedSize(horizontal: false, vertical: true)
			.padding(.horizontal, LauncherTokens.Spacing.panel)
		}
	}

	private var regionBinding: Binding<GameRegion?> {
		Binding(
			get: { installation.region },
			set: { region in
				if let region { selectRegion(region) }
			}
		)
	}

	private struct UpdateBanner {
		let title: LocalizedStringResource
		let detail: LocalizedStringResource
		let systemImage: String
		let showsRetry: Bool
	}

	private var updateBanner: UpdateBanner? {
		switch updateState {
		case .checking, .current:
			nil
		case .updateRequired(let version):
			UpdateBanner(
				title: "Update before setup",
				detail:
					"Version \(version) is available. Install the newer launcher and open it again. Setup waits so its steps match the version you use.",
				systemImage: "arrow.down.app",
				showsRetry: false
			)
		case .checkFailed:
			UpdateBanner(
				title: "Update check unavailable",
				detail:
					"The launcher could not look for updates. You can continue now; it will try again later.",
				systemImage: "wifi.exclamationmark",
				showsRetry: true
			)
		}
	}

	static func requiredSetupReason(schema: Int) -> LocalizedStringResource {
		switch schema {
		case 2:
			"Display settings work differently in this version. Confirm display mode, rendering, and cursor once."
		case 3:
			"Version 1.0 downloads the game runtime separately and can use the new ARM64 runtime. Setup installs it once. Your server, game location, and settings stay as they are."
		case 4:
			"Updates can now follow the Canary channel in Settings → Updates. Confirm your setup once to continue."
		default:
			"The launcher changed how an important setting works. Confirm your setup once so everything keeps working."
		}
	}
}
