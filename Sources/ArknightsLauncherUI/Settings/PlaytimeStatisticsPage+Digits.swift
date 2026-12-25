// SPDX-License-Identifier: MPL-2.0

import SwiftUI

/// Tracks each ASCII digit that the same number continues after, so units and the space before
/// them keep their spacing.
nonisolated func tighteningDigits(in text: String, by tracking: CGFloat) -> AttributedString {
	func isDigit(_ character: Character?) -> Bool {
		character.map { ("0"..."9").contains($0) } ?? false
	}
	var result = AttributedString()
	var rest = Substring(text)
	while let character = rest.popFirst() {
		var part = AttributedString(String(character))
		// One separator of any locale: a comma, a period, a space, or an apostrophe.
		let continuesNumber =
			isDigit(rest.first)
			|| (rest.first?.isLetter == false && isDigit(rest.dropFirst().first))
		if isDigit(character) && continuesNumber {
			part.tracking = tracking
		}
		result += part
	}
	return result
}
