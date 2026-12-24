// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsCustomization
import ArknightsDesignSystem
import SwiftUI

struct WallpaperCategoryFilter: View {
	@Binding var selection: WallpaperCategory?
	// Wallpaper counts for each category (and, under the `nil` key, the total across every
	// category) among whatever's currently in play — the active search text and tag pills —
	// so a count reflects what picking that option would actually show, not the whole catalog.
	let counts: [WallpaperCategory?: Int]
	// Every operator identified among the currently shown wallpapers, most-featured first —
	// picking one commits it as an exact-tag search pill, the same as typing its name would.
	let operatorCounts: [OperatorArtCount]
	let onSelectOperator: (String) -> Void

	var body: some View {
		GlassMenuPicker(
			selection: $selection,
			options: options,
			listTitle: { category in

				"\(title(for: category)) (\(counts[category] ?? 0))"
			},
			trailingMenuItems: {
				if !operatorCounts.isEmpty {
					Menu("Operators") {
						ForEach(operatorCounts) { entry in
							Button {
								onSelectOperator(entry.tag)
							} label: {
								Text(
									"\(entry.displayName) (\(entry.count))",
									comment:
										"Gallery menu item showing operator name (%1$@) and wallpaper count (%2$lld), e.g. 'Amiya (12)'."
								)
							}
						}
					}
				}
			}
		)
		.accessibilityLabel(Text("Wallpaper type"))
	}

	private var options: [(value: WallpaperCategory?, title: String)] {
		([nil] + WallpaperCategory.allCases.map { $0 }).map { ($0, title(for: $0)) }
	}

	private func title(for category: WallpaperCategory?) -> String {
		switch category {
		case nil: String(localized: "All Types")
		case .story: String(localized: "Story")
		case .commemorative: String(localized: "Commemorative")
		case .celebration: String(localized: "Celebration")
		case .holiday: String(localized: "Holiday")
		}
	}
}
