// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import SwiftUI

struct PresetGalleryEmptyView: View {
	let text: LocalizedStringResource
	let systemImage: String

	var body: some View {
		ContentUnavailableView {
			Label {
				Text(text)
			} icon: {
				Image(systemName: systemImage)
			}
		}
		.frame(maxWidth: .infinity, minHeight: LauncherTokens.Layout.galleryPlaceholderMinHeight)
	}
}
