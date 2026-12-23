// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsCustomization
import ArknightsDesignSystem
import SwiftUI

private enum PresetGallerySuggestion: Identifiable {
	case avatar(PresetAvatar)
	case wallpaperTerm(String)

	var id: String {
		switch self {
		case .avatar(let avatar): "avatar_\(avatar.id)"
		case .wallpaperTerm(let term): "wallpaper_term_\(term)"
		}
	}

	var title: String {
		switch self {
		case .avatar(let avatar): avatar.name
		case .wallpaperTerm(let term): term
		}
	}

	var accessibilityTitle: String { title }

	var compactTitle: String { title }
}

struct PresetGallerySuggestions: View {
	let destination: PresetGalleryDestination
	let avatars: [PresetAvatar]
	let wallpaperTerms: [String]
	let onSelect: (String) -> Void
	@Environment(\.accessibilityReduceMotion) private var reduceMotion

	// Only ever offers tag/title-word completions for Artwork, never a whole matching
	// wallpaper as a suggestion chip — the grid below already shows those results directly,
	// so a chip here is worth showing only when it can actually complete what's being typed.
	private var suggestions: [PresetGallerySuggestion] {
		if destination == .artwork {
			return wallpaperTerms.map { .wallpaperTerm($0) }
		}
		return avatars.prefix(AppConstants.Presets.gallerySuggestionLimit).map { .avatar($0) }
	}

	var body: some View {
		ScrollView(.horizontal, showsIndicators: false) {
			HStack(spacing: LauncherTokens.Spacing.control) {
				ForEach(suggestions) { suggestion in
					PresetGallerySuggestionChip(
						destination: destination,
						suggestion: suggestion,
						onSelect: onSelect
					)
				}
			}
		}
		.scrollClipDisabled()
		.padding(.bottom, suggestions.isEmpty ? 0 : LauncherTokens.Spacing.control)
		.animation(
			LauncherMotion.animation(.state, reduceMotion: reduceMotion),
			value: suggestions.map(\.id)
		)
	}
}

private struct PresetGallerySuggestionChip: View {
	@Environment(\.launcherTheme) private var theme
	let destination: PresetGalleryDestination
	let suggestion: PresetGallerySuggestion
	let onSelect: (String) -> Void
	@FocusState private var isFocused: Bool
	private static let chipMaxWidth: CGFloat = 220

	var body: some View {
		Button {
			onSelect(suggestion.title)
		} label: {
			HStack(spacing: LauncherTokens.Spacing.compact) {
				Image(
					systemName: destination == .artwork ? "tag" : "person.crop.square"
				)
				Text(suggestion.compactTitle)
					.font(.caption.weight(.medium))
					.lineLimit(1)
					.truncationMode(.tail)
			}
			.padding(.horizontal, LauncherTokens.Spacing.content)
			.padding(.vertical, LauncherTokens.Spacing.control)
			.frame(maxWidth: Self.chipMaxWidth, alignment: .leading)
			.contentShape(Capsule())
			.adaptiveControlForeground(
				isFocused ? theme.accentInk : theme.textSecondary,
				disabledTint: theme.textSecondary
			)
			.adaptiveControlSurface(
				tint: theme.controlStroke,
				in: Capsule()
			)
		}
		.buttonStyle(ActionPressStyle())
		.focused($isFocused)
		.keyboardFocusIndicator(in: Capsule())
		.accessibilityLabel(Text(suggestion.accessibilityTitle))
		.accessibilityHint(Text("Select and use this exact title in the search"))
		.transition(.opacity)
	}
}
