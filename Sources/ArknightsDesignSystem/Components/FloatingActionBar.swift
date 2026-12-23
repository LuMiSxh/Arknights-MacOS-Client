// SPDX-License-Identifier: MPL-2.0

import SwiftUI

/// Shared fade behind floating footer controls so scroll content remains legible.
package struct FloatingActionFooterFade: View {
	package let height: CGFloat?
	@Environment(\.accessibilityReduceTransparency) private var reduceTransparency
	@Environment(\.launcherTheme) private var theme

	package init(height: CGFloat? = nil) {
		self.height = height
	}

	package var body: some View {
		Group {
			if reduceTransparency {
				// Opaque in this mode, so the footer matches the sheet instead of a black strip.
				theme.sheetTint
			} else {
				// Fades into the sheet itself. A black fade stays see-through on a dark sheet
				// and lets scrolled rows show behind the floating controls.
				LinearGradient(
					stops: [
						.init(color: .clear, location: 0),
						.init(color: theme.sheetTint, location: 0.6),
					],
					startPoint: .top,
					endPoint: .bottom
				)
			}
		}
		.frame(height: height)
		.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
		.allowsHitTesting(false)
	}
}

/// Shared floating glass container for modal and onboarding actions. Single-row actions remain
/// capsule-like; expanded action groups use a fixed-radius rounded rectangle.
package struct FloatingActionBar<Content: View>: View {

	var spacing: CGFloat = LauncherTokens.Spacing.content
	@ViewBuilder package let content: Content
	@State private var contentHeight: CGFloat = 0

	package init(
		spacing: CGFloat = LauncherTokens.Spacing.content,
		@ViewBuilder content: () -> Content
	) {
		self.spacing = spacing
		self.content = content()
	}

	package var body: some View {
		HStack(spacing: spacing) {
			content
		}
		.padding(LauncherTokens.Spacing.control)
		.background {
			GeometryReader { proxy in
				Color.clear.preference(
					key: FloatingActionBarHeightPreferenceKey.self,
					value: proxy.size.height
				)
			}
		}
		.launcherSurface(.footer, in: barShape)
		.onPreferenceChange(FloatingActionBarHeightPreferenceKey.self) { height in
			guard abs(height - contentHeight) > 0.5 else { return }
			contentHeight = height
		}
	}

	private var isExpanded: Bool {
		contentHeight > LauncherTokens.Layout.footerFadeHeight
	}

	private var barShape: AnyShape {
		isExpanded
			? AnyShape(
				RoundedRectangle(
					cornerRadius: LauncherTokens.Radius.panel, style: .continuous))
			: AnyShape(Capsule())
	}
}

private struct FloatingActionBarHeightPreferenceKey: PreferenceKey {
	static let defaultValue: CGFloat = 0

	static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
		value = max(value, nextValue())
	}
}

package struct FloatingDoneButton: View {
	let title: LocalizedStringResource?
	let verbatimTitle: String?
	let action: () -> Void

	package init(title: LocalizedStringResource = "Done", action: @escaping () -> Void) {
		self.title = title
		verbatimTitle = nil
		self.action = action
	}

	package init(verbatimTitle: String, action: @escaping () -> Void) {
		title = nil
		self.verbatimTitle = verbatimTitle
		self.action = action
	}

	package var body: some View {
		Group {
			if let title {
				CapsuleActionButton(
					title: title,
					systemImage: "checkmark",
					tone: .accent,
					action: action
				)
			} else if let verbatimTitle {
				CapsuleActionButton(
					verbatimTitle: verbatimTitle,
					systemImage: "checkmark",
					tone: .accent,
					action: action
				)
			}
		}
		.controlSize(.large)
		.keyboardShortcut(.defaultAction)
	}
}
