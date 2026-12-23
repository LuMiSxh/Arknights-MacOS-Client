// SPDX-License-Identifier: MPL-2.0

import SwiftUI

/// Page-level banner that explains why the whole page is locked. Place it above the first panel.
package struct SettingsLockBanner: View {
	private let reason: Text
	@Environment(\.launcherTheme) private var theme

	package init(reason: LocalizedStringResource) {
		self.reason = Text(reason)
	}

	package init(verbatimReason reason: String) {
		self.reason = Text(verbatim: reason)
	}

	package var body: some View {
		HStack(spacing: LauncherTokens.Spacing.control) {
			Image(systemName: "lock.fill")
				.foregroundStyle(theme.textSecondary)
				.accessibilityHidden(true)
			reason
				.font(.callout)
				.foregroundStyle(theme.textPrimary)
				.fixedSize(horizontal: false, vertical: true)
			Spacer(minLength: 0)
		}
		.padding(.horizontal, LauncherTokens.Spacing.content)
		.padding(.vertical, LauncherTokens.ControlPadding.settingsRowVertical)
		.frame(maxWidth: .infinity, alignment: .leading)
		.launcherSurface(.group)
		.accessibilityElement(children: .combine)
	}
}
