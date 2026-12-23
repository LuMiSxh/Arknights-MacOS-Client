// SPDX-License-Identifier: MPL-2.0

import SwiftUI

/// Explanatory text inside a panel that is not a row detail. Shows a fact or a disabled reason.
package struct SettingsFootnote: View {
	private let content: Text
	@Environment(\.launcherTheme) private var theme

	package init(_ text: LocalizedStringResource) {
		content = Text(text)
	}

	package init(verbatim text: String) {
		content = Text(verbatim: text)
	}

	package var body: some View {
		content
			.font(.caption)
			.foregroundStyle(theme.textSecondary)
			.fixedSize(horizontal: false, vertical: true)
	}
}
