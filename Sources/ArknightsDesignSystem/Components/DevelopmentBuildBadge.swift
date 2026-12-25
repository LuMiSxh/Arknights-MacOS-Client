// SPDX-License-Identifier: MPL-2.0

import SwiftUI

/// Compact pill identifying a development or developer-preview build.
package struct DevelopmentBuildBadge: View {
	let label: String
	@Environment(\.launcherTheme) private var theme

	package init(label: String = "DEV") {
		self.label = label
	}

	package var body: some View {
		HStack(spacing: LauncherTokens.Spacing.compact) {
			Image(systemName: "wrench.and.screwdriver.fill")
				.font(.caption2)
				.accessibilityHidden(true)
			Text(label)
				.font(.caption2.weight(.semibold))
				.tracking(0.6)
		}
		.adaptiveTintForeground(theme.warningInk)
		.padding(.horizontal, LauncherTokens.Spacing.control)
		.padding(.vertical, LauncherTokens.Spacing.compact)
		.adaptiveGlassEffect(
			tint: theme.warningGlassTint,
			borderTint: theme.warningGlassStroke,
			in: Capsule(),
			showsBorder: true,
			isInteractive: false
		)
		.accessibilityLabel(Text(verbatim: "Development build"))
	}
}
