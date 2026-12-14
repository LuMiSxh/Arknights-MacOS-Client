// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsCustomization

@Suite("Endfield artwork cache")
struct ArtworkCacheEndfieldTests {
	@Test
	func endfieldRedirectValidatorAllowsOnlyOfficialGryphlineHosts() {
		let validator = ArtworkCache.endfieldRedirectValidator()
		#expect(validator(URL(string: "https://gl-utils-public.hg-cdn.com/bg.mp4")!))
		#expect(validator(URL(string: "https://web-static.hg-cdn.com/endfield/title.png")!))
		#expect(!validator(URL(string: "http://gl-utils-public.hg-cdn.com/bg.mp4")!))
		#expect(!validator(URL(string: "https://gl-utils-public.hg-cdn.com:8443/bg.mp4")!))
		#expect(!validator(URL(string: "https://evil.example.com/bg.mp4")!))
	}

	@Test
	func cachedEndfieldBackgroundReturnsStillAndVideoWhenPresent() throws {
		let temp = try TemporaryDirectory("ArtworkCacheEndfieldTests")
		defer { temp.remove() }
		let cache = ArtworkCache(directory: temp.url)
		let key = "abc123"
		try key.write(
			to: temp.url.appending(path: "active-endfield.txt"), atomically: true, encoding: .utf8)
		try Data("webp-bytes".utf8).write(
			to: temp.url.appending(path: "official-endfield-\(key).webp"))

		let stillOnly = try cache.cachedEndfieldBackground()
		#expect(stillOnly?.cacheKey == key)
		#expect(stillOnly?.stillData == Data("webp-bytes".utf8))
		#expect(stillOnly?.videoURL == nil)

		let videoURL = temp.url.appending(path: "official-endfield-\(key).mp4")
		try Data("mp4-bytes".utf8).write(to: videoURL)
		let withVideo = try cache.cachedEndfieldBackground()
		#expect(withVideo?.videoURL == videoURL)
	}
}
