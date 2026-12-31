// SPDX-License-Identifier: MPL-2.0

import Testing

@testable import ArknightsLauncherUI

@MainActor
struct ArtworkLayerStackTests {
	@Test
	func replacingKeepsOnlyTheNewLayer() {
		let first = ArtworkLayer(content: .fallback)
		let second = ArtworkLayer(content: .fallback)
		var stack = ArtworkLayerStack()
		stack.replace(with: first)
		stack.replace(with: second)
		#expect(stack.layers.map(\.id) == [second.id])
	}

	@Test
	func settlingTheNewestLayerDropsTheLayersBeneathIt() {
		let base = ArtworkLayer(content: .fallback)
		let top = ArtworkLayer(content: .fallback)
		var stack = ArtworkLayerStack()
		stack.replace(with: base)
		stack.push(top)
		stack.settle(base.id)
		#expect(stack.layers.map(\.id) == [base.id, top.id])
		stack.settle(top.id)
		#expect(stack.layers.map(\.id) == [top.id])
	}

	@Test
	func aFadeThatEndsWhileANewerLayerIsFadingInKeepsTheNewerLayer() {
		let first = ArtworkLayer(content: .fallback)
		let second = ArtworkLayer(content: .fallback)
		let third = ArtworkLayer(content: .fallback)
		var stack = ArtworkLayerStack()
		stack.replace(with: first)
		stack.push(second)
		stack.push(third)
		stack.settle(second.id)
		#expect(stack.layers.map(\.id) == [first.id, second.id, third.id])
		stack.settle(third.id)
		#expect(stack.layers.map(\.id) == [third.id])
	}
}
