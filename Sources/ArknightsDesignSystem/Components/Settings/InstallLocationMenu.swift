// SPDX-License-Identifier: MPL-2.0

import SwiftUI

/// The **Change…** menu for the game files location, shared by setup and Settings.
package struct InstallLocationMenu: View {
	let isDisabled: Bool
	let chooseNewLocation: () -> Void
	let locateExistingInstallation: () -> Void

	package init(
		isDisabled: Bool,
		chooseNewLocation: @escaping () -> Void,
		locateExistingInstallation: @escaping () -> Void
	) {
		self.isDisabled = isDisabled
		self.chooseNewLocation = chooseNewLocation
		self.locateExistingInstallation = locateExistingInstallation
	}

	package var body: some View {
		GlassActionMenu(
			title: "Change…",
			systemImage: "arrow.triangle.swap",
			isDisabled: isDisabled
		) {
			Button("Choose New Location…", action: chooseNewLocation)
			Button("Locate Existing Installation…", action: locateExistingInstallation)
		}
	}
}
