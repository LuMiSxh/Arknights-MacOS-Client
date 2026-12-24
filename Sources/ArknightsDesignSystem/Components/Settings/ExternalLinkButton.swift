// SPDX-License-Identifier: MPL-2.0

import SwiftUI

/// A button that opens a browser, Finder, Mail, or System Settings. It has no ellipsis and carries the external-link icon.
package struct ExternalLinkButton: View {
	let title: LocalizedStringResource
	let action: () -> Void

	package init(
		title: LocalizedStringResource,
		action: @escaping () -> Void
	) {
		self.title = title
		self.action = action
	}

	package var body: some View {
		CapsuleActionButton(
			title: title,
			systemImage: "arrow.up.right.square",
			tone: .neutral,
			action: action
		)
	}
}
