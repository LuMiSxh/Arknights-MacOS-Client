// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

extension RuntimeLane {
	/// One sentence that says what the lane does. The setup step and Settings both show it.
	package var localizedSummary: LocalizedStringResource {
		switch self {
		case .arm: "Runs natively on Apple silicon."
		case .x86: "Runs through Rosetta 2."
		}
	}

	package var summary: String {
		String(localized: localizedSummary)
	}
}
