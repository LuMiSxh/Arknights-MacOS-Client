// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsCustomization
import ArknightsDesignSystem
import ArknightsGameInstallation
import SwiftUI

/// The official logo of a server, or the server name in text when the logo does not load.
struct ArknightsWordmark: View {
	let logo: OfficialLogoStore.State
	let region: GameRegion
	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@Environment(\.colorScheme) private var colorScheme

	var body: some View {
		WordmarkLayerHost(
			wordmark: WordmarkLayerView.Wordmark(
				region: region, logo: logo, text: fallbackText,
				ink: colorScheme == .light ? .black : .white),
			reduceMotion: reduceMotion
		)
		.frame(
			width: LauncherTokens.Layout.wordmarkWidth,
			height: LauncherTokens.Layout.wordmarkHeight
		)
		.padding(.trailing, LauncherTokens.Spacing.page)
		.accessibilityElement()
		.accessibilityLabel(
			Text(
				"Arknights \(region.displayName) macOS client",
				comment:
					"VoiceOver label for the server logo on Home: %1$@ is the server name (e.g. 'Global')."
			)
		)
	}

	private var fallbackText: String {
		switch region {
		case .global: "ARKNIGHTS · GLOBAL"
		case .japan: "ARKNIGHTS · JAPAN"
		case .korea: "ARKNIGHTS · KOREA"
		case .taiwan: "ARKNIGHTS · TAIWAN"
		case .china: "ARKNIGHTS · CHINA"
		case .chinaBilibili: "ARKNIGHTS · CHINA · BILIBILI"
		}
	}
}

private struct WordmarkLayerHost: NSViewRepresentable {
	let wordmark: WordmarkLayerView.Wordmark
	let reduceMotion: Bool

	func makeNSView(context: Context) -> WordmarkLayerView {
		WordmarkLayerView()
	}

	func updateNSView(_ view: WordmarkLayerView, context: Context) {
		view.show(wordmark, reduceMotion: reduceMotion)
	}

	static func dismantleNSView(_ view: WordmarkLayerView, coordinator: Void) {
		view.stop()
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
