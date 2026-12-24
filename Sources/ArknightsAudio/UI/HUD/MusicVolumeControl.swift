// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import SwiftUI

/// Keeps volume secondary to playback: hovering or focusing reveals the level, while the
/// compact speaker remains a direct mute toggle and restores the last audible setting.
struct MusicVolumeControl: View {
	@Environment(\.launcherTheme) private var theme
	@Binding var volume: Double
	let isMuted: Bool
	let isDisabled: Bool
	let toggleMute: () -> Void
	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@FocusState private var focusedElement: FocusedElement?
	@State private var isHovering = false

	var body: some View {
		HStack(spacing: LauncherTokens.Spacing.control) {
			Button(action: toggleMute) {
				Label {
					Text(muteButtonTitle)
				} icon: {
					Image(systemName: speakerSymbol)
				}
				.labelStyle(.iconOnly)
				.font(LauncherTokens.Typography.hudControlGlyph)
				.adaptiveControlForeground(
					theme.textPrimary,
					disabledTint: theme.textTertiary,
					isDisabled: isDisabled
				)
				.frame(
					width: AppConstants.Music.secondaryControlDimension,
					height: AppConstants.Music.secondaryControlDimension
				)
				.contentShape(Circle())
			}
			.buttonStyle(ActionPressStyle())
			.focused($focusedElement, equals: .speaker)
			.focusEffectDisabled(true)
			.keyboardFocusIndicator(isFocused: focusedElement == .speaker, in: Circle())
			.disabled(isDisabled)
			.accessibilityValue(
				Text(isMuted ? "Muted" : volumeAccessibilityValue)
			)
			.help(Text(muteButtonTitle))

			if isExpanded {
				Slider(value: $volume, in: 0...1, step: 0.05)
					.tint(theme.accentFill)
					.frame(width: AppConstants.Music.volumeSliderWidth)
					.focused($focusedElement, equals: .slider)
					.focusEffectDisabled(true)
					.keyboardFocusIndicator(
						isFocused: focusedElement == .slider,
						in: Capsule()
					)
					.accessibilityLabel("Music volume")
					.accessibilityValue(Text(volumeAccessibilityValue))
					.disabled(isDisabled)
					.transition(.opacity.combined(with: .move(edge: .leading)))
			}
		}
		.frame(
			width: isExpanded
				? AppConstants.Music.volumeControlExpandedWidth
				: AppConstants.Music.secondaryControlDimension,
			height: AppConstants.Music.secondaryControlDimension,
			alignment: .leading
		)
		.adaptiveControlSurface(
			tint: theme.textPrimary,
			isDisabled: isDisabled,
			in: Capsule()
		)
		.contentShape(Capsule())
		.clipped()
		.onHover { isHovering = $0 }
		.animation(
			LauncherMotion.animation(.disclosure, reduceMotion: reduceMotion),
			value: isExpanded
		)
	}

	private var isExpanded: Bool {
		isHovering || focusedElement != nil
	}

	private var muteButtonTitle: LocalizedStringResource {
		isMuted ? "Unmute music" : "Mute music"
	}

	private var speakerSymbol: String {
		if isMuted { return "speaker.slash.fill" }
		return switch volume {
		case ...0: "speaker.fill"
		case ..<0.34: "speaker.wave.1.fill"
		case ..<0.67: "speaker.wave.2.fill"
		default: "speaker.wave.3.fill"
		}
	}

	private var volumeAccessibilityValue: LocalizedStringResource {
		"\(Int(volume * 100)) percent"
	}

	private enum FocusedElement: Hashable {
		case speaker
		case slider
	}
}
