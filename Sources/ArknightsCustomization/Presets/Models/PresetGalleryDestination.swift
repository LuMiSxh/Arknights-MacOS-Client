// SPDX-License-Identifier: MPL-2.0

import Foundation

package enum PresetGalleryDestination: String, Identifiable, Sendable {
	case artwork
	case operatorIcons

	package var id: String { rawValue }

	package var title: LocalizedStringResource {
		switch self {
		case .artwork: "Artwork Gallery"
		case .operatorIcons: "Choose an Operator"
		}
	}

	package var subtitle: LocalizedStringResource {
		switch self {
		case .artwork:
			"Choose a background for the launcher."
		case .operatorIcons:
			"Choose one operator for both Dock icons."
		}
	}

	package var searchPlaceholder: LocalizedStringResource {
		switch self {
		case .artwork: "Search artwork…"
		case .operatorIcons: "Search operators…"
		}
	}

	package var loadingText: LocalizedStringResource {
		switch self {
		case .artwork: "Loading official wallpapers…"
		case .operatorIcons: "Loading operators…"
		}
	}

	package var emptyText: LocalizedStringResource {
		switch self {
		case .artwork: "No matching artwork"
		case .operatorIcons: "No matching operators"
		}
	}
}
