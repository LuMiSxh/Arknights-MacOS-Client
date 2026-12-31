// SPDX-License-Identifier: MPL-2.0

import SwiftUI

/// Shows one content at a time. When `id` changes, the old content fades out in place and then
/// the new one fades in. Values that change on every tick must not be part of `id`.
package struct ContentSwap<ID: Hashable, Content: View>: View {
	private let id: ID
	private let swap: LauncherMotion.Swap
	private let alignment: Alignment
	private let arrivalOffset: CGSize
	private let content: Content
	@Environment(\.accessibilityReduceMotion) private var reduceMotion

	/// - Parameter arrivalOffset: Distance from which the new content travels to its place. Reduce
	///   Motion ignores it.
	package init(
		id: ID,
		_ swap: LauncherMotion.Swap,
		alignment: Alignment = .center,
		arrivalOffset: CGSize = .zero,
		@ViewBuilder content: () -> Content
	) {
		self.id = id
		self.swap = swap
		self.alignment = alignment
		self.arrivalOffset = arrivalOffset
		self.content = content()
	}

	package var body: some View {
		ZStack(alignment: alignment) {
			content
				.id(id)
				.transition(.swap(swap, arrivalOffset: reduceMotion ? .zero : arrivalOffset))
		}
		// Reduce Motion turns the animations of the views around this one off, but keeps this fade.
		.transaction(value: id) {
			$0.disablesAnimations = false
			$0.animation = swap.arrival
		}
	}
}

/// Fades content in and out. Content that leaves takes no clicks or VoiceOver focus. It is not
/// disabled: that would gray its controls and hide its scroll bar, which moves the whole page.
private struct InertFadeTransition: Transition {
	func body(content: Content, phase: TransitionPhase) -> some View {
		let isLeaving = phase == .didDisappear
		content
			.opacity(phase.isIdentity ? 1 : 0)
			.allowsHitTesting(!isLeaving)
			.accessibilityHidden(isLeaving)
	}
}

extension AnyTransition {
	package static var inertFade: AnyTransition { AnyTransition(InertFadeTransition()) }

	/// The two halves of a `ContentSwap`, for content that only appears or only leaves.
	package static func swap(
		_ swap: LauncherMotion.Swap, arrivalOffset: CGSize = .zero
	) -> AnyTransition {
		.asymmetric(
			insertion: .offset(arrivalOffset).combined(with: .opacity).animation(swap.arrival),
			removal: .inertFade.animation(LauncherMotion.Swap.departure))
	}
}
