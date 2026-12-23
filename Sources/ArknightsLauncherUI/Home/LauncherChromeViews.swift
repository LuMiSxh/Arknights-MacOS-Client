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
			if let logo {
				officialLogo(logo)
					.id(wordmarkIdentity)
					.transition(wordmarkTransition)
			} else {
				Text(wordmarkFallback)
					.font(LauncherTokens.Typography.wordmark)
					.minimumScaleFactor(0.7)
					.lineLimit(1)
					.id(wordmarkIdentity)
					.transition(wordmarkTransition)
			}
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
		.animation(wordmarkAnimation, value: wordmarkIdentity)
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

	private var wordmarkIdentity: String {
		"\(region.rawValue).\(logo == nil ? "fallback" : "official").\(isLightScheme ? "light" : "dark")"
	}

	private var wordmarkAnimation: Animation? {
		LauncherMotion.animation(.crossfade, reduceMotion: reduceMotion)
	}

	private var wordmarkTransition: AnyTransition {
		.materialize(reduceMotion: reduceMotion, scale: 0.98)
	}
}

struct LauncherPopupView: View {
	let popup: LauncherPopup

	let dismiss: () -> Void
	let openAction: () -> Void
	@State private var contentHeight: CGFloat = 0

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
			.onGeometryChange(for: CGFloat.self) { proxy in
				proxy.size.height
			} action: { newHeight in
				contentHeight = newHeight
			}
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
	}

	private var popupHeight: CGFloat {
		guard contentHeight > 0 else { return LauncherTokens.Layout.popupDefaultHeight }
		return min(
			max(
				contentHeight + LauncherTokens.Layout.popupContentInset,
				LauncherTokens.Layout.modalMinimumHeight),
			LauncherTokens.Layout.popupMaximumHeight)
	}
}
