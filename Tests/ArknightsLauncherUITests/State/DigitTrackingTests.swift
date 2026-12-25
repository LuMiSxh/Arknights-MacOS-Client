// SPDX-License-Identifier: MPL-2.0

import SwiftUI
import Testing

@testable import ArknightsLauncherUI

@Test func digitTrackingTightensOnlyTheInsideOfNumbers() {
	func tightened(_ text: String) -> [Int] {
		let attributed = tighteningDigits(in: text, by: -0.4)
		return attributed.characters.indices.enumerated().compactMap { offset, index in
			let next = attributed.characters.index(after: index)
			return attributed[index..<next].runs.first?.tracking == -0.4 ? offset : nil
		}
	}

	#expect(tightened("1,042 hr, 18 min") == [0, 2, 3, 10])
	#expect(tightened("1.042 Std., 5 Min.") == [0, 2, 3])
	#expect(tightened("142小时18分钟") == [0, 1, 5])
	// French groups thousands with a narrow no-break space.
	#expect(tightened("1\u{202F}042 h 18 min") == [0, 2, 3, 8])
}
