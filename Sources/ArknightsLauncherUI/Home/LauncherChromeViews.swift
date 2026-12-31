// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import ArknightsGameInstallation
import SwiftUI

struct ArknightsWordmark: View {
	let logo: NSImage?
	let region: GameRegion
	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@Environment(\.colorScheme) private var colorScheme

	var body: some View {
		ZStack(alignment: .leading) {
			wordmark
				.id(region)
				.transition(regionTransition)
		}
		.frame(
			width: LauncherTokens.Layout.wordmarkWidth,
			height: LauncherTokens.Layout.wordmarkHeight,
			alignment: .leading
		)
		.shadow(
			color: LauncherVisuals.Shade.wordmarkShadow,
			radius: LauncherTokens.Layout.wordmarkShadowRadius,
			y: LauncherTokens.Layout.wordmarkShadowYOffset
		)
		.padding(.trailing, LauncherTokens.Spacing.page)
		.launcherAnimation(.present, value: region)
		.launcherAnimation(.state, value: logo != nil)
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(
			Text(
				"Arknights \(region.displayName) macOS client",
				comment:
					"VoiceOver label for the server logo on Home: %1$@ is the server name (e.g. 'Global')."
			)
		)
	}

	private var isLightScheme: Bool { colorScheme == .light }

	/// The logo source color depends on the publisher. Invert it when that color differs from the
	/// home scheme's foreground: white on the dark home, black on the light home.
	@ViewBuilder
	private func officialLogo(_ logo: NSImage) -> some View {
		let image = Image(nsImage: logo).resizable().scaledToFit()
		if (region.publisher != .yostar) != isLightScheme {
			image.colorInvert()
		} else {
			image
		}
	}

	private var wordmarkFallback: String {
		switch region {
		case .global: "ARKNIGHTS · GLOBAL"
		case .japan: "ARKNIGHTS · JAPAN"
		case .korea: "ARKNIGHTS · KOREA"
		case .taiwan: "ARKNIGHTS · TAIWAN"
		case .china: "ARKNIGHTS · CHINA"
		case .chinaBilibili: "ARKNIGHTS · CHINA · BILIBILI"
		}
	}

	@ViewBuilder
	private var wordmark: some View {
		if let logo {
			officialLogo(logo)
		} else {
			Text(wordmarkFallback)
				.font(LauncherTokens.Typography.wordmark)
				.minimumScaleFactor(0.7)
				.lineLimit(1)
		}
	}

	/// A new server is revealed by one wipe once the old wordmark has faded out. Reduce Motion
	/// keeps only the fades.
	private var regionTransition: AnyTransition {
		let reveal = LauncherMotion.animation(for: .present, reduceMotion: reduceMotion)
			.delay(LauncherMotion.leaveDuration(reduceMotion: reduceMotion))
		let entrance: AnyTransition =
			reduceMotion
			? .opacity
			: .modifier(active: LeadingWipe(progress: 0), identity: LeadingWipe(progress: 1))
		return .asymmetric(
			insertion: entrance.animation(reveal),
			removal: .opacity.animation(
				LauncherMotion.animation(for: .dismiss, reduceMotion: reduceMotion))
		)
	}
}

/// Reveals content from its leading edge through a hard edge. `progress` is the revealed fraction.
private struct LeadingWipe: ViewModifier, Animatable {
	var progress: CGFloat

	var animatableData: CGFloat {
		get { progress }
		set { progress = newValue }
	}

	func body(content: Content) -> some View {
		content.mask(alignment: .leading) {
			Rectangle().scaleEffect(x: progress, anchor: .leading)
		}
	}
}

struct LauncherPopupView: View {
	let popup: LauncherPopup

	let dismiss: () -> Void
	let openAction: () -> Void
	@State private var fittingHeight: CGFloat = 0

	var body: some View {
		ThemedModalView(
			verbatimTitle: popup.title,

			width: LauncherTokens.Layout.popupWidth,
			height: popupHeight
		) {
			Group {
				switch popup.content {
				case .markdown(let source):
					MarkdownDocument(source: source)
				case .attributed(let content):
					Text(content)
				}
			}
			.frame(maxWidth: .infinity, alignment: .leading)
			.textSelection(.enabled)
			.pointerStyle(.default)
		} actions: {
			if let actionTitle = popup.actionTitle {
				CapsuleActionButton(
					verbatimTitle: actionTitle,
					tone: .accent,
					action: openAction
				)
				.keyboardShortcut(.defaultAction)

				CapsuleActionButton(
					verbatimTitle: popup.dismissTitle, tone: .neutral, action: dismiss
				)
			} else {
				FloatingDoneButton(
					verbatimTitle: popup.dismissTitle,
					action: dismiss
				)
			}
		}
		.onFittingHeightChange { fittingHeight = $0 }
	}

	private var popupHeight: CGFloat {
		guard fittingHeight > 0 else { return LauncherTokens.Layout.popupDefaultHeight }
		return min(
			max(fittingHeight, LauncherTokens.Layout.modalMinimumHeight),
			LauncherTokens.Layout.popupMaximumHeight)
	}
}
