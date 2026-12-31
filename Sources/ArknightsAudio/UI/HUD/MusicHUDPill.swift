// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import SwiftUI

/// Morphs the now-playing HUD into an in-place controller without covering the launcher.
package struct MusicHUDPill: View {
	@Bindable var settings: LauncherPreferencesController
	let musicTitle: String?
	package let accentColor: Color
	let openCurrentMusicURL: () -> Void
	let controller: BackgroundMusicController
	@Binding var isExpanded: Bool
	@Environment(\.launcherTheme) private var theme
	@ScaledMetric(relativeTo: .caption) private var titleLineHeight =
		AppConstants.Music.titleLineHeight
	@ScaledMetric(relativeTo: .caption) private var collapsedPlayerHeight =
		AppConstants.Music.collapsedPlayerHeight
	private static let expandedSpacing: CGFloat = 9
	private static let titleStackSpacing: CGFloat = 1

	package init(
		settings: LauncherPreferencesController,
		musicTitle: String?,
		accentColor: Color,
		openCurrentMusicURL: @escaping () -> Void,
		controller: BackgroundMusicController,
		isExpanded: Binding<Bool>
	) {
		self.settings = settings
		self.musicTitle = musicTitle
		self.accentColor = accentColor
		self.openCurrentMusicURL = openCurrentMusicURL
		self.controller = controller
		_isExpanded = isExpanded
	}

	package var body: some View {
		if let musicTitle {
			ExpandableHUDPill(
				systemImage: "music.note",
				iconFont: .caption2.weight(.medium),
				toggleNoun: "music controls",
				accessibilityValue: musicTitle,
				expandedSpacing: Self.expandedSpacing,
				sizing: HUDPillSizing(
					collapsedHeight: collapsedPlayerHeight,
					collapsedMaxWidth: AppConstants.Music.expandedPlayerWidth,
					expandedWidth: AppConstants.Music.expandedPlayerWidth,
					expandedMaxWidth: AppConstants.Music.expandedPlayerWidth,
					expandedMinHeight: AppConstants.Music.expandedPlayerHeight
				),
				isExpanded: $isExpanded
			) {
				VStack(alignment: .leading, spacing: Self.titleStackSpacing) {
					OverflowingMusicTitle(title: musicTitle, isPlaying: controller.isPlaying)
						.font(.caption.monospaced().weight(.medium))
						.foregroundStyle(theme.textSecondary)
						.frame(height: titleLineHeight, alignment: .leading)
						.frame(
							maxWidth: isExpanded
								? .infinity
								: AppConstants.Music.collapsedTitleMaxWidth,
							alignment: .leading
						)
						// The scrolling text redraws on its own, so without a group it would leave
						// its moving clip while the pill opens or closes.
						.geometryGroup()
					if isExpanded {
						Text(playbackStatus)
							.font(.caption)
							.adaptiveControlForeground(theme.accentInk)
							.transition(.swap(.text))
					}
				}
			} detail: {
				HStack(spacing: LauncherTokens.Spacing.compact) {
					if controller.canNavigatePlaylist {
						MusicPlayerControlButton(
							title: "Previous Track",
							systemImage: "backward.end.fill",
							accentColor: accentColor,
							isDisabled: controller.controlsAreUnavailable,
							action: controller.playPreviousTrack
						)
					}

					MusicPlayerControlButton(
						title:
							controller.isPlaying
							? LocalizedStringResource(
								"music.control.pause",
								defaultValue: "Pause",
								comment:
									"VoiceOver label for the music HUD button that pauses background music playback."
							)
							: LocalizedStringResource(
								"music.control.play",
								defaultValue: "Play",
								comment:
									"VoiceOver label for the music HUD button that starts or resumes background music playback."
							),
						systemImage: controller.isPlaying ? "pause.fill" : "play.fill",
						accentColor: accentColor,
						isProminent: true,
						isDisabled: controller.controlsAreUnavailable,
						action: controller.togglePlayback
					)

					if controller.canNavigatePlaylist {
						MusicPlayerControlButton(
							title: "Next Track",
							systemImage: "forward.end.fill",
							accentColor: accentColor,
							isDisabled: controller.controlsAreUnavailable,
							action: controller.playNextTrack
						)
					}

					MusicVolumeControl(
						volume: $settings.launcherMusicVolume,
						isMuted: controller.isMuted,
						isDisabled: controller.controlsAreUnavailable,
						toggleMute: controller.toggleMute
					)

					Spacer(minLength: 0)

					MusicPlayerControlButton(
						title: "Open on YouTube",
						systemImage: "arrow.up.right.square",
						accentColor: accentColor,
						isDisabled: controller.controlsAreUnavailable,
						action: openCurrentMusicURL
					)
				}
				.padding(.horizontal, LauncherTokens.Spacing.content)
				.frame(maxWidth: .infinity, alignment: .leading)
			}
		}
	}

	private var playbackStatus: LocalizedStringResource {
		if controller.isSilencedForGame { return "Paused while the game is running" }
		if controller.isUnavailable { return "Music unavailable" }
		if controller.isChangingTrack { return "Changing track…" }
		return controller.isPlaying
			? LocalizedStringResource(
				"Playing",
				comment: "Music HUD status label while background music is playing."
			)
			: LocalizedStringResource(
				"music.status.paused",
				defaultValue: "Paused",
				comment: "Music HUD status label when background music playback is paused."
			)
	}
}
