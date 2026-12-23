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

/// Whether the launcher shell or the game asks a step's questions.
nonisolated enum OnboardingStepScope: Sendable {
	case shell
	case game
}

nonisolated enum OnboardingStep: Int, CaseIterable, Codable, Identifiable, Sendable {
	case server = 11
	case install = 16
	case preferences = 17

	var id: Int { rawValue }

	var title: LocalizedStringResource {
		switch self {
		case .server: "Server"
		case .install: "Install"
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

	var scope: OnboardingStepScope {
		switch self {
		case .server, .install: .game
		case .preferences: .shell
		}
	}
}
