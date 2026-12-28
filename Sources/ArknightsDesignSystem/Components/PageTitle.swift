// SPDX-License-Identifier: MPL-2.0

import SwiftUI

/// Title of a Settings page, a setup page, or one of the launcher's own dialogs.
package struct PageTitle: View {
	private enum Title {
		case localized(LocalizedStringResource)
		case verbatim(String)
	}

	private let title: Title
	@Environment(\.locale) private var locale

	package init(_ title: LocalizedStringResource) {
		self.title = .localized(title)
	}

	package init(verbatim title: String) {
		self.title = .verbatim(title)
	}

	package var body: some View {
		ZStack(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
			// Keeps the Oswald line height and baseline when every character is Chinese.
			Text(verbatim: " ").hidden()
			Text(styledTitle)
		}
		.font(LauncherTokens.Typography.pageTitle)
	}

	private var styledTitle: AttributedString {
		var styled = AttributedString(resolvedTitle)
		guard let chineseFont = LauncherTokens.Typography.pageTitleChinese(for: locale)
		else { return styled }
		var index = styled.startIndex
		while index < styled.endIndex {
			let next = styled.characters.index(after: index)
			if styled.characters[index].isChineseGlyph {
				styled[index..<next].font = chineseFont
			}
			index = next
		}
		return styled
	}

	private var resolvedTitle: String {
		switch title {
		case .verbatim(let text): return text
		case .localized(var resource):
			resource.locale = locale
			return String(localized: resource)
		}
	}
}

extension Character {
	/// Ideographs, CJK punctuation, and full-width forms.
	fileprivate var isChineseGlyph: Bool {
		guard let scalar = unicodeScalars.first else { return false }
		return scalar.properties.isIdeographic
			|| (0x3000...0x303F).contains(scalar.value)
			|| (0xFF00...0xFFEF).contains(scalar.value)
	}
}
