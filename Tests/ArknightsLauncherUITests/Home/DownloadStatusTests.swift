// SPDX-License-Identifier: MPL-2.0

import Testing

@testable import ArknightsLauncherUI

@MainActor
struct DownloadStatusTests {
	@Test(
		arguments: [
			("42%", "", "42%"),
			("Paused · 42%", "Paused · ", "42%"),
			("已暂停 · 100%", "已暂停 · ", "100%"),
			("Extracting runtime…", "Extracting runtime…", nil),
		] as [(String, String, String?)])
	func separatesTheLabelFromATrailingPercentage(
		title: String, label: String, percentage: String?
	) {
		let parts = DownloadStatus(
			title: title, widestTitle: title, detail: nil, rate: nil, accessibilityValue: ""
		).titleParts

		#expect(parts.label == label)
		#expect(parts.percentage == percentage)
	}
}
