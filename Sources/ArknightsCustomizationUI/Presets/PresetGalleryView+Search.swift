// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsCustomization
import ArknightsDesignSystem
import SwiftUI

struct PresetGallerySearchBar: View {
	@Environment(\.launcherTheme) private var theme
	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	let destination: PresetGalleryDestination
	@Binding var searchText: String
	@Binding var committedTags: [String]
	@FocusState private var isFocused: Bool

	private static var canonicalTags: [String: String] {
		Dictionary(
			WallpaperTagCatalog.shared.values.flatMap(\.self).map {
				(PresetSearch.normalized($0), $0)
			},
			uniquingKeysWith: { first, _ in first }
		)
	}
	private static let contentHeight: CGFloat = 20

	var body: some View {
		HStack(spacing: LauncherTokens.Spacing.control) {
			Image(systemName: "magnifyingglass")
				.font(.caption)
				.adaptiveControlForeground(theme.accentInk, disabledTint: theme.textSecondary)
				.accessibilityHidden(true)

			if destination == .artwork {
				ForEach(committedTags, id: \.self) { tag in
					tagButton(tag)
				}
			}

			TextField(String(localized: destination.searchPlaceholder), text: $searchText)
				.textFieldStyle(.plain)
				.focused($isFocused)
				.frame(height: Self.contentHeight)
				.accessibilityLabel("Search gallery")
				.onKeyPress(.delete) {
					guard searchText.isEmpty, !committedTags.isEmpty else { return .ignored }
					committedTags.removeLast()
					return .handled
				}

			if !searchText.isEmpty || !committedTags.isEmpty {
				Button {
					searchText = ""
					committedTags = []
				} label: {
					Image(systemName: "xmark.circle.fill")
						.font(.callout)
						.imageScale(.large)
						.adaptiveControlForeground(
							theme.textSecondary, disabledTint: theme.textSecondary
						)
						.frame(width: Self.contentHeight, height: Self.contentHeight)
						.contentShape(Rectangle())
				}
				.buttonStyle(ActionPressStyle())
				.accessibilityLabel("Clear search")
			}
		}
		.font(.callout)
		.launcherFieldSurface(isFocused: isFocused)
		.focusEffectDisabled(true)
		.animation(LauncherMotion.animation(.state, reduceMotion: reduceMotion), value: isFocused)
		.onChange(of: searchText) { _, _ in promoteTrailingTag() }
	}

	private func tagButton(_ tag: String) -> some View {
		Button {
			committedTags.removeAll { $0 == tag }
		} label: {
			HStack(spacing: LauncherTokens.Spacing.compact) {
				Text(tag)
					.font(.caption.weight(.medium))
					.lineLimit(1)
				Image(systemName: "xmark")
					.font(LauncherTokens.Typography.tagGlyph)
					.frame(width: Self.contentHeight, height: Self.contentHeight)
			}
			.adaptiveControlForeground(
				theme.textSecondary,
				disabledTint: theme.textSecondary.opacity(
					LauncherVisuals.Control.disabledForegroundOpacity)
			)
			.padding(.leading, LauncherTokens.Spacing.control)
			.padding(.trailing, LauncherTokens.Spacing.compact)
			.padding(.vertical, LauncherTokens.Spacing.compact)
			.contentShape(Capsule())
			.adaptiveControlSurface(tint: theme.controlStroke, in: Capsule())
		}
		.buttonStyle(ActionPressStyle())
		.keyboardFocusIndicator(in: Capsule())
		.frame(height: Self.contentHeight)
		.accessibilityLabel(
			Text(
				"Remove \(tag) tag",
				comment: "VoiceOver label on a filter chip remove button: %1$@ is the tag name."
			)
		)
	}

	private func promoteTrailingTag() {
		guard destination == .artwork, searchText.hasSuffix(" ") else { return }
		guard
			let (tag, remainingText) = PresetSearch.trailingKnownTag(
				in: searchText, canonicalTagsByNormalizedForm: Self.canonicalTags)
		else { return }

		searchText = remainingText
		if !committedTags.contains(tag) {
			committedTags.append(tag)
		}
	}
}
