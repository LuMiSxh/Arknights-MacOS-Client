// SPDX-License-Identifier: MPL-2.0

import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsLauncherUI

@MainActor
struct LauncherOfficialLogoTests {
	@Test
	func theLogoOfANewServerDoesNotWaitForItsMetadata() async {
		// No branding request is ever answered.
		let api = BlockingBrandingAPI()
		let model = makeModel(api: api, installer: ControllableInstaller())
		let root = model.paths.applicationSupportRoot
		defer { try? FileManager.default.removeItem(at: root) }  // best effort: test storage
		await api.waitForBrandingRequest()

		model.selectRegion(.korea)
		#expect(model.customization.officialLogo.state(for: .korea) == .loading)
		await waitForCondition {
			model.customization.officialLogo.state(for: .korea) != .loading
		}

		guard case .available = model.customization.officialLogo.state(for: .korea) else {
			Issue.record("The logo did not arrive.")
			return
		}
		await api.resolveBranding()
	}
}
