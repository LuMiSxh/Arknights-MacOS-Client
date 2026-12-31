// SPDX-License-Identifier: MPL-2.0

import SwiftUI

#warning(
	"Technical debt (#145): the two Sendable warnings below come from the macOS 15 ForEach workaround. Remove it when macOS 15 support ends."
)

/// On macOS 15, SwiftUI calls a `ForEach` content closure off the main thread while it lays
/// containers out, and a main-actor closure traps in the Swift 6 runtime there. This control
/// therefore finishes every segment on the main actor, in `body`, and hands the content
/// closure only the finished array. The closure is `@Sendable`, so calling it from any thread
/// is legal, and the selection mutation stays in `Button`'s `@MainActor` action.
///
/// Technical debt for macOS 15 only (reported on 15.8.3, #145): once the launcher stops
/// supporting macOS 15, build the segments straight in the `ForEach` content closure again
/// and delete this workaround.
package struct AdaptiveSegmentedControl<Option: Hashable & Sendable, Label: View>: View {
	@Binding private var selection: Option
	@Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@Environment(\.isEnabled) private var environmentIsEnabled
	@Environment(\.launcherTheme) private var theme
	@Namespace private var thumbNamespace
	private let options: [Option]
	private let isDisabled: Bool
	private let systemImages: [String]
	private let label: (Option) -> Label

	package init(
		selection: Binding<Option>,
		options: [Option],
		isDisabled: Bool = false,
		systemImages: [String] = [],
		@ViewBuilder label: @escaping (Option) -> Label
	) {
		_selection = selection
		self.options = options
		self.isDisabled = isDisabled
		self.systemImages = systemImages
		self.label = label
	}

	@ViewBuilder
	package var body: some View {
		let segments = makeSegments()

		HStack(spacing: LauncherTokens.Spacing.compact) {
			ForEach(segments.indices, id: \.self) { @Sendable index in
				segments[index]
			}
		}
		.fixedSize()
		.padding(LauncherTokens.ControlPadding.segmentTrack)
		.background { Capsule().fill(theme.trackFill) }
		.overlay { Capsule().stroke(theme.trackStroke, lineWidth: 1) }
		.disabled(isDisabled)
		.opacity(effectiveDisabled ? 0.4 : 1)
	}

	private func makeSegments() -> [some View] {
		options.indices.map { index in
			let option = options[index]
			let isSelected = selection == option
			return segment(option: option, index: index, isSelected: isSelected)
		}
	}

	private func select(_ option: Option) {
		let fromIndex = options.firstIndex(of: selection) ?? 0
		let toIndex = options.firstIndex(of: option) ?? 0
		let animation = LauncherMotion.animation(
			for: .select, reduceMotion: reduceMotion, hops: abs(toIndex - fromIndex))
		withAnimation(animation) {
			selection = option
		}
	}

	/// Icons appear only when every option has one; otherwise the label stands alone.
	@ViewBuilder
	private func segmentContent(_ option: Option, index: Int, isSelected: Bool) -> some View {
		HStack(spacing: LauncherTokens.Spacing.compact) {
			if systemImages.count == options.count {
				SwiftUI.Label {
					label(option)
				} icon: {
					Image(systemName: systemImages[index])
				}
				.labelStyle(SegmentLabelStyle())
			} else {
				label(option)
			}
			if differentiateWithoutColor && isSelected {
				Image(systemName: "checkmark")
					.font(.caption2.weight(.medium))
					.accessibilityHidden(true)
			}
		}
		.font(.callout.weight(.medium))
		.foregroundStyle(isSelected ? theme.accentInk : theme.textSecondary)
		.launcherAnimation(.state, value: isSelected)
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		.padding(.horizontal, LauncherTokens.ControlPadding.segmentHorizontal)
		.padding(.vertical, LauncherTokens.ControlPadding.segmentVertical)
		.contentShape(Capsule())
	}

	@ViewBuilder
	private func segment(option: Option, index: Int, isSelected: Bool) -> some View {
		Button {
			select(option)
		} label: {
			segmentContent(option, index: index, isSelected: isSelected)
		}
		.buttonStyle(SegmentPressStyle())
		.keyboardFocusIndicator(in: Capsule())
		.background {
			if reduceMotion {
				selectedThumb
					.opacity(isSelected ? 1 : 0)
					.launcherAnimation(.state, value: isSelected)
			} else if isSelected {
				selectedThumb.matchedGeometryEffect(id: "thumb", in: thumbNamespace)
			}
		}
		.accessibilityAddTraits(isSelected ? .isSelected : [])
	}

	private var selectedThumb: some View {
		Color.clear
			.adaptiveGlassEffect(
				tint: theme.accentGlassTint,
				borderTint: theme.accentGlassStroke,
				in: Capsule(),
				showsBorder: true
			)
	}

	private var effectiveDisabled: Bool {
		isDisabled || !environmentIsEnabled
	}
}

/// Places the icon left of the title, at small image scale.
private struct SegmentLabelStyle: LabelStyle {
	func makeBody(configuration: Configuration) -> some View {
		HStack(spacing: 6) {
			configuration.icon.imageScale(.small)
			configuration.title
		}
	}
}

/// Scales only the segment label on press. The thumb stays still. Reduce Motion drops the
/// scale and keeps only the opacity dip, as `ActionPressStyle` does.
private struct SegmentPressStyle: ButtonStyle {
	func makeBody(configuration: Configuration) -> some View {
		SegmentPressBody(configuration: configuration)
	}
}

private struct SegmentPressBody: View {
	let configuration: ButtonStyleConfiguration
	@Environment(\.accessibilityReduceMotion) private var reduceMotion

	var body: some View {
		configuration.label
			.opacity(reduceMotion && configuration.isPressed ? 0.86 : 1)
			.scaleEffect(scale)
			.launcherAnimation(
				configuration.isPressed ? .press : .release, value: configuration.isPressed)
	}

	private var scale: CGFloat {
		guard !reduceMotion, configuration.isPressed else { return 1 }
		return LauncherMotion.subtlePressedScale
	}
}

#Preview("Selection") {
	AdaptiveSegmentedControl(
		selection: .constant("second"), options: ["first", "second", "third"]
	) { option in
		Text(option.capitalized)
	}
	.padding()
}
