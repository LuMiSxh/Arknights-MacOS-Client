// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

// Raw values start above 10 so steps saved by 0.6.1 (0 through 6) never decode and setup
// starts cleanly at Server. Existing 1.0 raw values for Server (11) and Install (16) keep
// their meaning.
/// Which way a step change travels, so the page transition and Back agree.
nonisolated enum OnboardingTravelDirection: Sendable {
	case forward
	case backward
}

nonisolated enum OnboardingStep: Int, CaseIterable, Codable, Identifiable, Sendable {
	case server = 11
	case install = 16
	case preferences = 17

	var id: Int { rawValue }

	var title: LocalizedStringResource {
		switch self {
		case .server: "Server"
		case .install:
			LocalizedStringResource(
				"onboarding.step.install",
				defaultValue: "Install",
				comment: "Setup assistant sidebar step title for installing the runtime and game."
			)
		case .preferences: "Preferences"
		}
	}

	var systemImage: String {
		switch self {
		case .server: "globe"
		case .install: "shippingbox"
		case .preferences: "slider.horizontal.3"
		}
	}
}
