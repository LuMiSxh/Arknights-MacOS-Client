// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameRuntime
import SwiftUI

// Arknights: Endfield runs only on the ARM64 runtime. This page shows that requirement and reuses
// the setup runtime install; the game files install from Home.
struct OnboardingEndfieldRuntimeView: View {
	let runtimeSelection: RuntimeSelectionController
	let isRunning: Bool

	var body: some View {
		OnboardingPage(
			step: .endfieldRuntime,
			subtitle: "Arknights: Endfield needs the ARM64 runtime"
		) {
			SettingsPanel(title: "Runtime") {
				SettingsActionRow(title: "ARM64 (Apple Silicon)", detail: detail) {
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
		}
	}

	private var detail: String {
		guard runtimeSelection.availableLanes.contains(.arm) else {
			return
				"This Mac cannot run it. Arknights: Endfield needs Apple Silicon and macOS 26.5 or later."
		}
		if runtimeSelection.isInstalling || isRunning { return "Installing the ARM64 runtime." }
		return switch runtimeSelection.state(for: .arm) {
		case .current: "The ARM64 runtime is installed."
		case .outdated: "The ARM64 runtime needs an update."
		case .notInstalled: "The ARM64 runtime downloads when you continue."
		}
	}
}
