// SPDX-License-Identifier: MPL-2.0

/// Controls what happens to the launcher window after a game launched from it becomes visible.
package enum LauncherAfterLaunchBehavior: String, CaseIterable, Sendable, Identifiable {
	case keepOpen
	case hide
	case hideAndQuit

	package var id: String { rawValue }
}
