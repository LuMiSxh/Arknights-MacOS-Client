// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import SwiftUI

/// Single circular Liquid Glass satellite button to the left of the bottom HUD capsule.
/// Opens a popover listing both games with Endfield's optical Canary badge and triggers a
/// one-time Canary warning the first time the user switches to Endfield.
struct GameSwitcherButton: View {
	let activeGame: Game
	let isDisabled: Bool
	let isEndfieldSupported: Bool
	let isEndfieldInstalled: Bool
	let dismissedCanaryWarning: Bool
	let onSelectGame: (Game) -> Void
	let onDismissCanaryWarning: () -> Void

	@State private var isPopoverPresented = false
	@State private var isCanaryWarningPresented = false
	@Environment(\.launcherTheme) private var theme

	var body: some View {
		Button {
			isPopoverPresented.toggle()
		} label: {
			ZStack(alignment: .bottomTrailing) {
				Image(systemName: iconName(for: activeGame))
					.font(.title3.weight(.semibold))
					.foregroundStyle(theme.textPrimary)
					.frame(width: 48, height: 48)
				Image(systemName: "chevron.up.chevron.down")
					.font(.caption2)
					.foregroundStyle(theme.textSecondary)
					.padding(4)
			}
			.launcherSurface(.footer, in: Circle())
		}
		.buttonStyle(.plain)
		.disabled(isDisabled)
		.opacity(isDisabled ? 0.5 : 1)
		.help("Switch game")
		.accessibilityLabel("Switch game, currently \(displayName(for: activeGame))")
		.popover(isPresented: $isPopoverPresented, arrowEdge: .top) {
			VStack(alignment: .leading, spacing: LauncherTokens.Spacing.control) {
				gameRow(
					game: .arknights,
					subtitle: "Arknights PC",
					showsCanaryBadge: false
				)
				Divider().overlay(theme.hairline)
				gameRow(
					game: .endfield,
					subtitle: endfieldSubtitle,
					showsCanaryBadge: true
				)
			}
			.padding(LauncherTokens.Spacing.content)
			.frame(width: 248)
		}
		.confirmationDialog(
			"Switch to Arknights: Endfield (Canary)?",
			isPresented: $isCanaryWarningPresented,
			titleVisibility: .visible
		) {
			Button("Switch to Endfield") {
				onDismissCanaryWarning()
				onSelectGame(.endfield)
			}
			Button("Cancel", role: .cancel) {}
		} message: {
			Text(
				"Arknights: Endfield support is in Canary testing. It requires macOS 26.5 or later on Apple Silicon with the ARM64 runtime, and the first Vulkan launch compiles shaders for several minutes."
			)
		}
	}

	private func gameRow(
		game: Game,
		subtitle: String,
		showsCanaryBadge: Bool
	) -> some View {
		Button {
			isPopoverPresented = false
			guard game != activeGame else { return }
			if game == .endfield && !dismissedCanaryWarning {
				isCanaryWarningPresented = true
			} else {
				onSelectGame(game)
			}
		} label: {
			HStack(spacing: LauncherTokens.Spacing.content) {
				Image(systemName: iconName(for: game))
					.font(.body.weight(.semibold))
					.foregroundStyle(game == activeGame ? theme.accentInk : theme.textSecondary)
					.frame(width: 28, height: 28)
					.background(
						Circle().fill(
							game == activeGame ? theme.accentFill.opacity(0.18) : theme.controlFill)
					)
				VStack(alignment: .leading, spacing: 2) {
					HStack(spacing: LauncherTokens.Spacing.control) {
						Text(displayName(for: game))
							.font(.subheadline.weight(.semibold))
							.foregroundStyle(theme.textPrimary)
						if showsCanaryBadge {
							Text("Canary")
								.font(.caption2.weight(.semibold))
								.foregroundStyle(theme.warningInk)
								.padding(.horizontal, 8)
								.padding(.vertical, 2)
								.background(
									Capsule().fill(theme.warning.opacity(0.18))
								)
						}
					}
					Text(subtitle)
						.font(.caption)
						.foregroundStyle(theme.textSecondary)
				}
				Spacer(minLength: 0)
				if game == activeGame {
					Image(systemName: "checkmark")
						.font(.caption.weight(.bold))
						.foregroundStyle(theme.accentInk)
				}
			}
			.padding(.horizontal, LauncherTokens.Spacing.control)
			.padding(.vertical, 4)
			.contentShape(RoundedRectangle(cornerRadius: LauncherTokens.Radius.control))
		}
		.buttonStyle(.plain)
	}

	private var endfieldSubtitle: String {
		if !isEndfieldSupported { return "Requires macOS 26.5+" }
		return isEndfieldInstalled ? "Installed · ARM64" : "Gryphline Global · ARM64"
	}

	private func iconName(for game: Game) -> String {
		switch game {
		case .arknights: "rhombus.fill"
		case .endfield: "cube.transparent.fill"
		}
	}

	private func displayName(for game: Game) -> String {
		switch game {
		case .arknights: "Arknights"
		case .endfield: "Arknights: Endfield"
		}
	}
}
