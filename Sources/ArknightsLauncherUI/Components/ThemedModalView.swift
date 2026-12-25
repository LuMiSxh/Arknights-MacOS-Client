// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import SwiftUI

struct ThemedModalView<Content: View, Actions: View>: View {
	private let titleText: Text
	private let subtitleText: Text?

	let width: CGFloat
	let height: CGFloat
	let minimumWidth: CGFloat
	let minimumHeight: CGFloat
	@ViewBuilder let content: Content
	@ViewBuilder let actions: Actions
	@Environment(\.launcherWindowSize) private var launcherWindowSize
	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@State private var hasEntered = false
	@State private var headerHeight: CGFloat = 0
	@State private var contentHeight: CGFloat = 0
	@State private var footerHeight: CGFloat = 0
	private var fittingHeightChange: (CGFloat) -> Void = { _ in }

	init(
		title: LocalizedStringResource,
		verbatimSubtitle: String? = nil,
		width: CGFloat,
		height: CGFloat,
		minimumWidth: CGFloat = LauncherTokens.Layout.modalMinimumWidth,
		minimumHeight: CGFloat = LauncherTokens.Layout.modalMinimumHeight,
		@ViewBuilder content: () -> Content,
		@ViewBuilder actions: () -> Actions
	) {
		titleText = Text(title)
		subtitleText = verbatimSubtitle.map(Text.init(verbatim:))

		self.width = width
		self.height = height
		self.minimumWidth = minimumWidth
		self.minimumHeight = minimumHeight
		self.content = content()
		self.actions = actions()
	}

	init(
		verbatimTitle: String,
		verbatimSubtitle: String? = nil,
		width: CGFloat,
		height: CGFloat,
		minimumWidth: CGFloat = LauncherTokens.Layout.modalMinimumWidth,
		minimumHeight: CGFloat = LauncherTokens.Layout.modalMinimumHeight,
		@ViewBuilder content: () -> Content,
		@ViewBuilder actions: () -> Actions
	) {
		titleText = Text(verbatim: verbatimTitle)
		subtitleText = verbatimSubtitle.map(Text.init(verbatim:))

		self.width = width
		self.height = height
		self.minimumWidth = minimumWidth
		self.minimumHeight = minimumHeight
		self.content = content()
		self.actions = actions()
	}

	@Environment(\.launcherTheme) private var theme

	var body: some View {
		VStack(spacing: 0) {
			VStack(alignment: .leading, spacing: LauncherTokens.Spacing.control) {
				titleText
					.font(LauncherTokens.Typography.pageTitle)
				if let subtitleText {
					subtitleText
						.font(.body)
						.foregroundStyle(theme.textSecondary)
						.fixedSize(horizontal: false, vertical: true)
				}
				HStack(spacing: LauncherTokens.Spacing.control) {
					Rectangle()
						.fill(theme.accentFill)
						.frame(width: hasEntered || reduceMotion ? 48 : 0, height: 2)
					Rectangle().fill(theme.hairline)
						.frame(height: 1)
						.frame(maxWidth: .infinity)
						.scaleEffect(x: hasEntered || reduceMotion ? 1 : 0, anchor: .leading)
				}
			}
			.frame(maxWidth: .infinity, alignment: .leading)
			.padding(.horizontal, LauncherTokens.Spacing.page)
			.padding(.top, LauncherTokens.Spacing.page)
			.padding(.bottom, LauncherTokens.Spacing.panel)
			.onGeometryChange(for: CGFloat.self, of: \.size.height) { headerHeight = $0 }

			ScrollView {
				content
					.frame(maxWidth: .infinity, alignment: .leading)
					.padding(.horizontal, LauncherTokens.Spacing.page)
					.padding(.top, LauncherTokens.Spacing.compact)
					.padding(.bottom, LauncherTokens.Spacing.section)
					.onGeometryChange(for: CGFloat.self, of: \.size.height) { contentHeight = $0 }
			}
			.scrollIndicators(.automatic)
		}
		.safeAreaInset(edge: .bottom, spacing: 0) {
			FloatingActionBar {
				actions
			}
			.textSelection(.disabled)
			.padding(.top, LauncherTokens.Spacing.panel)
			.padding(.trailing, LauncherTokens.Spacing.page)
			.padding(.bottom, LauncherTokens.Spacing.panel)
			.frame(maxWidth: .infinity, alignment: .trailing)
			.background {
				FloatingActionFooterFade()
			}
			.onGeometryChange(for: CGFloat.self, of: \.size.height) { footerHeight = $0 }
		}
		.onChange(of: fittingHeight) { _, height in fittingHeightChange(height) }
		.frame(width: modalSize.width, height: modalSize.height)
		.launcherSurface(.modal)
		.modifier(ModalEntrance(hasEntered: hasEntered, reduceMotion: reduceMotion))
		.transition(
			reduceMotion
				? .opacity
				: .asymmetric(
					insertion: .identity,
					removal: .opacity.combined(with: .scale(scale: 0.98))
						.animation(LauncherMotion.Role.dismiss.animation()))
		)
		.onAppear {
			let entrance = LauncherMotion.animation(.present, reduceMotion: reduceMotion)
			withAnimation(entrance?.delay(LauncherMotion.modalEntranceDelay)) {
				hasEntered = true
			}
		}
	}

	/// Reports the height that shows all content without scrolling.
	func onFittingHeightChange(_ action: @escaping (CGFloat) -> Void) -> Self {
		var view = self
		view.fittingHeightChange = action
		return view
	}

	/// The height that shows all content without scrolling, or zero before the first layout.
	private var fittingHeight: CGFloat {
		guard contentHeight > 0 else { return 0 }
		return headerHeight + contentHeight + footerHeight
	}

	private var modalSize: CGSize {
		guard let launcherWindowSize else {
			return CGSize(width: width, height: height)
		}
		let margin: CGFloat = 28
		return CGSize(
			width: clamped(
				width,
				minimum: minimumWidth,
				available: launcherWindowSize.width - (margin * 2)
			),
			height: clamped(
				height,
				minimum: minimumHeight,
				available: launcherWindowSize.height - (margin * 2)
			)
		)
	}

	private func clamped(
		_ preferred: CGFloat,
		minimum: CGFloat,
		available: CGFloat
	) -> CGFloat {
		min(max(preferred, minimum), max(0, available))
	}
}

// Lets modal content settle in after the native sheet lifecycle has placed the window.
private struct ModalEntrance: ViewModifier {
	let hasEntered: Bool
	let reduceMotion: Bool

	func body(content: Content) -> some View {
		let entered = hasEntered || reduceMotion
		content
			.opacity(entered ? 1 : 0)
			.scaleEffect(entered ? 1 : 0.97)
	}
}
