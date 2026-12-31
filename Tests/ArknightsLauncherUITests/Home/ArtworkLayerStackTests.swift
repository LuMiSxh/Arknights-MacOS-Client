// SPDX-License-Identifier: MPL-2.0

import Testing

@testable import ArknightsLauncherUI

@MainActor
struct ArtworkLayerStackTests {
	private struct Layer: Identifiable {
		let id: Int
	}

	@Test
	func aChangeKeepsTheOldLayerUntilTheNewOneSettles() {
		var stack = ArtworkLayerStack<Layer>()
		stack.push(Layer(id: 1))
		stack.push(Layer(id: 2))
		#expect(stack.layers.map(\.id) == [1, 2])

		let settled = stack.settle(2)
		#expect(settled?.top.id == 2)
		#expect(settled?.dropped.map(\.id) == [1])
		#expect(stack.layers.map(\.id) == [2])
	}

	@Test
	func aChangeThatEndsUnderANewerOneDropsNothing() {
		var stack = ArtworkLayerStack<Layer>()
		stack.push(Layer(id: 1))
		stack.push(Layer(id: 2))
		stack.push(Layer(id: 3))
		let early = stack.settle(2)
		#expect(early == nil)
		#expect(stack.layers.map(\.id) == [1, 2, 3])

		let settled = stack.settle(3)
		#expect(settled?.dropped.map(\.id) == [1, 2])
	}
}
