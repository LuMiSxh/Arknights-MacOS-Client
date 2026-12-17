// SPDX-License-Identifier: MPL-2.0

import Foundation
import Testing

@testable import ArknightsLauncherUI

@Test(
	arguments: [
		("https://example.com/post", true),
		("arknights-client://settings/general", true),
		("arknights-client://settings", false),
		("arknights-client://settings/general/", false),
		("arknights-client://settings:80/general", false),
		("arknights-client://settings/general?", false),
		("arknights-client://settings/nowhere", false),
		("arknights-client://settings/developer", false),
		("arknights-client://home", false),
		("http://example.com/post", false),
		("file:///etc/passwd", false),
	])
func announcementEligibilityDependsOnActionLink(link: String, isEligible: Bool) throws {
	let announcement = LauncherAnnouncement(
		id: "one", enabled: true, title: "Title", body: "Body", actionTitle: "Open",
		actionURL: URL(string: link), minimumVersion: nil, maximumVersion: nil,
		startsAt: nil, endsAt: nil)

	#expect(announcement.isEligible(currentVersion: "1.0.8", now: .now, seenIDs: []) == isEligible)
}
