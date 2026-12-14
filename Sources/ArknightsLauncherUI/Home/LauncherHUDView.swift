// SPDX-License-Identifier: MPL-2.0

import ArknightsAudio
import ArknightsCore
import ArknightsGameInstallation
import ArknightsGameRuntime
import SwiftUI

struct LauncherHUDView: View {
	let activeGame: Game
	let lifecycle: LauncherLifecycleStore
	let settings: LauncherPreferencesController
	let arknights: ArknightsGame
	let endfield: EndfieldGame
	let runtimeSelection: RuntimeSelectionController
	let intelTranslation: IntelTranslationController
	let communication: LauncherCommunicationController
	let canSwitchRegion: Bool
	let accentColor: Color
	let homeColorScheme: ColorScheme
	let musicController: BackgroundMusicController
	let actions: LauncherHUDActions
	let selectGame: (Game) -> Void
	let developerExpandedPill: ExpandedPill?
	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@Environment(\.launcherTheme) private var theme
	@State private var expandedPill: ExpandedPill?

	var body: some View {
		ZStack(alignment: .bottom) {
			Color.clear
				.contentShape(Rectangle())
				.onTapGesture(perform: collapseExpandedPill)

			VStack(spacing: LauncherTokens.Spacing.control) {
				if activeGame == .arknights {
					hudPillRow
				}
				HStack(alignment: .center, spacing: LauncherTokens.Spacing.control) {
					GameSwitcherButton(
						activeGame: activeGame,
						isDisabled: lifecycle.activity != .idle,
						isEndfieldSupported: endfield.gameSession.isSupportedOnThisMac,
						isEndfieldInstalled: endfield.installation.isInstalled,
						dismissedCanaryWarning: settings.endfield.dismissedCanaryWarning,
						onSelectGame: selectGame,
						onDismissCanaryWarning: {
							settings.endfield.dismissedCanaryWarning = true
						}
					)
					.launcherTheme(accent: accentColor)
					.environment(\.colorScheme, homeColorScheme)
					controlBar
				}
			}
			.padding(LauncherTokens.Spacing.section)
		}
		.onChange(of: hasMusicPill) { _, _ in collapseUnavailablePill() }
		.onChange(of: hasVersionPill) { _, _ in collapseUnavailablePill() }
		.onChange(of: hasStatusPill) { _, _ in collapseUnavailablePill() }
		.onAppear(perform: syncDeveloperExpandedPill)
		.onChange(of: developerExpandedPill) { _, _ in syncDeveloperExpandedPill() }
	}

	private var controlBar: some View {
		HUDProgressSurface(
			lifecycle: lifecycle,
			installation: arknights.installation,
			runtimeSelection: runtimeSelection
		) {
			controlBarContent
		}
		.animation(stateAnimation, value: arknights.installation.isDownloading)
		.animation(stateAnimation, value: communication.shouldShowLauncherUpdateButton)
		.animation(stateAnimation, value: lifecycle.state.presentation.failure?.id)
		.launcherTheme(accent: accentColor)
		.environment(\.colorScheme, homeColorScheme)
		.launcherAnimation(.state, value: homeColorScheme)
	}

	@ViewBuilder
	private var controlBarContent: some View {
		if activeGame == .endfield {
			EndfieldControlBar(endfield: endfield, lifecycle: lifecycle)
		} else {
			arknightsControlBarContent
		}
	}

	private var arknightsControlBarContent: some View {
		HStack(spacing: LauncherTokens.Spacing.panel) {
			LauncherActivityStatusView(
				lifecycle: lifecycle,
				installation: arknights.installation,
				runtimeSelection: runtimeSelection
			)
			.id(arknights.installation.isDownloading ? "download-progress" : "launcher-status")
			.transition(.opacity)
			.frame(maxWidth: .infinity, alignment: .leading)

			HStack(spacing: LauncherTokens.Spacing.control) {
				if communication.shouldShowLauncherUpdateButton {
					CapsuleActionButton(
						title: "Install Update",
						systemImage: "arrow.down.app",
						tone: .neutral,
						action: actions.openLauncherUpdate
					)
					.disabled(!communication.canOpenLauncherUpdate)
					.transition(primaryActionTransition)
					.help("Install the latest launcher update")
				}

				if lifecycle.state.presentation.failure?.blocksGameLaunch == true {
					CapsuleActionButton(
						title: "Show Details",
						systemImage: "info.circle",
						tone: .neutral,
						action: actions.showFailureDetails
					)
					.controlSize(.large)
					.transition(primaryActionTransition)
				}

				LauncherPrimaryActionView(
					presentation: LauncherPrimaryActionPresentation(
						installation: arknights.installation,
						gameSession: arknights.gameSession,
						intelTranslation: intelTranslation,
						runtimeSelection: runtimeSelection,
						lifecycle: lifecycle,
						installOrUpdate: actions.installOrUpdate,
						cancelDownload: actions.cancelDownload,
						installRuntime: actions.installRuntime,
						launch: actions.launch,
						stopGame: actions.stopGame
					)
				)
				.disabled(lifecycle.state.presentation.failure?.blocksGameLaunch == true)
			}
		}
		.padding(LauncherTokens.Spacing.panel)
	}

	// Takes the `LauncherTokens.Spacing.control` VStack spacing above `controlBar` only when a
	// pill has content, mirroring the pill visibility checks.
	@ViewBuilder
	private var hudPillRow: some View {
		if hasMusicPill || hasVersionPill || hasStatusPill {
			HStack {
				Spacer(minLength: 16)
				AdaptiveGlassGroup(spacing: LauncherTokens.Spacing.control) {
					HStack(alignment: .bottom, spacing: LauncherTokens.Spacing.control) {
						if hasMusicPill {
							MusicHUDPill(
								settings: settings,
								musicTitle: musicController.currentMusicTitle,
								accentColor: accentColor,
								openCurrentMusicURL: musicController.openCurrentMusicURL,
								controller: musicController,
								isExpanded: expandedBinding(for: .music)
							)
							.modifier(siblingFocus(for: .music))
							.transition(hudPillTransition(index: 0))
						}
						if hasVersionPill {
							VersionHUDPill(
								lifecycle: lifecycle,
								installation: arknights.installation,
								gameSession: arknights.gameSession,
								checkGameUpdates: actions.checkGameUpdates,
								isExpanded: expandedBinding(for: .version)
							)
							.modifier(siblingFocus(for: .version))
							.transition(hudPillTransition(index: 1))
						}
						if hasStatusPill {
							StatusHUDPill(
								preferences: arknights.preferences,
								installation: arknights.installation,
								canSwitchRegion: canSwitchRegion,
								accentColor: accentColor,
								selectRegion: actions.selectRegion,
								isExpanded: expandedBinding(for: .status)
							)
							.modifier(siblingFocus(for: .status))
							.transition(hudPillTransition(index: 2))
						}
					}
				}
			}
			.padding(.trailing, AppConstants.HUD.pillRowTrailingInset)
			.transition(hudPillTransition(index: 0))
			.animation(stateAnimation, value: hasMusicPill)
			.animation(stateAnimation, value: hasVersionPill)
			.animation(stateAnimation, value: hasStatusPill)
			.launcherTheme(accent: accentColor)
			.environment(\.colorScheme, homeColorScheme)
			.launcherAnimation(.state, value: homeColorScheme)
		}
	}

	private var hasMusicPill: Bool {
		settings.showsPlayingMusic && musicController.currentMusicTitle != nil
	}

	private var hasVersionPill: Bool {
		settings.showsGameVersion && arknights.installation.gameVersionText != nil
	}

	private var hasStatusPill: Bool {
		StatusHUDPill.shows(for: arknights.preferences)
	}

	private var stateAnimation: Animation? {
		LauncherMotion.animation(.state, reduceMotion: reduceMotion)
	}

	private var primaryActionTransition: AnyTransition {
		.materialize(reduceMotion: reduceMotion, scale: 0.96, anchor: .trailing)
	}

	// Pills rise out of the control bar one after another instead of popping in together.
	private func hudPillTransition(index: Int) -> AnyTransition {
		let insertion = AnyTransition.materialize(
			reduceMotion: reduceMotion,
			scale: 0.96,
			anchor: .bottom
		)
		.animation(LauncherMotion.staggered(.state, index: index, reduceMotion: reduceMotion))
		let removal = AnyTransition.materialize(
			reduceMotion: reduceMotion,
			scale: 0.96,
			anchor: .bottom
		)
		.animation(LauncherMotion.animation(.dismiss, reduceMotion: reduceMotion))
		return .asymmetric(insertion: insertion, removal: removal)
	}

	// Recedes the pills that are not expanded so the open panel reads as the focus.
	private func siblingFocus(for pill: ExpandedPill) -> HUDSiblingFocus {
		HUDSiblingFocus(
			isReceded: expandedPill != nil && expandedPill != pill,
			reduceMotion: reduceMotion
		)
	}

	private func expandedBinding(for pill: ExpandedPill) -> Binding<Bool> {
		Binding(
			get: { expandedPill == pill },
			set: { isExpanded in
				if isExpanded {
					expandedPill = pill
				} else if expandedPill == pill {
					expandedPill = nil
				}
			}
		)
	}

	private func collapseUnavailablePill() {
		guard
			(expandedPill == .music && !hasMusicPill)
				|| (expandedPill == .version && !hasVersionPill)
				|| (expandedPill == .status && !hasStatusPill)
		else { return }
		expandedPill = nil
	}

	private func collapseExpandedPill() {
		guard expandedPill != nil else { return }
		withAnimation(HUDPillMotion.expansionAnimation(reduceMotion: reduceMotion)) {
			expandedPill = nil
		}
	}

	private func syncDeveloperExpandedPill() {
		expandedPill = developerExpandedPill
	}
}

private struct HUDSiblingFocus: ViewModifier {
	let isReceded: Bool
	let reduceMotion: Bool

	func body(content: Content) -> some View {
		content
			.opacity(isReceded ? 0.62 : 1)
			.animation(LauncherMotion.fade(reduceMotion: reduceMotion), value: isReceded)
	}
}

/// The HUD pill a developer preview asks the launcher to expand.
enum ExpandedPill: Equatable {
	case music
	case version
	case status
}
