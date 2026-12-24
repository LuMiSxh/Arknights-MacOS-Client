// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsCustomization

@MainActor
struct CustomArtworkImportTests {
	@Test
	func aReplacedVideoWithTheSameFirstFrameGetsANewThemeKey() async throws {
		let fixture = try makeCustomizationController()
		defer { fixture.temporary.remove() }
		let poster = try #require(solidImage(.systemRed).tiffRepresentation)
		let video = fixture.paths.customVideo(.mp4)
		try FileManager.default.createDirectory(
			at: video.deletingLastPathComponent(), withIntermediateDirectories: true)
		try poster.write(to: fixture.paths.customVideoPoster)
		let posterKey = try await CustomizationImageIO.prepareArtwork(
			poster, source: fixture.paths.customVideoPoster)
		let modified = Date(timeIntervalSince1970: 1_000)

		var keys: [String?] = []
		for contents in ["first", "second!"] {
			try Data(contents.utf8).write(to: video)
			try FileManager.default.setAttributes(
				[.modificationDate: modified], ofItemAtPath: video.path)
			_ = await fixture.controller.loadCustomArtwork()
			keys.append(fixture.controller.activeThemeCacheKey)
		}

		#expect(keys == ["\(posterKey).5.1000.0", "\(posterKey).7.1000.0"])
	}

	@Test
	func aLinkIsRejectedAsACustomVideo() async throws {
		let temporary = try TemporaryDirectory("CustomVideoLinkTests")
		defer { temporary.remove() }
		let target = temporary.url.appending(path: "target.mp4")
		let link = temporary.url.appending(path: "link.mp4")
		try Data("video".utf8).write(to: target)
		try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

		do {
			_ = try await CustomizationVideoIO.makePoster(of: link, maximumEdge: 64)
			Issue.record("The link was accepted.")
		} catch CustomizationError.invalidCustomVideo(let rejected) {
			#expect(rejected == link)
		}
	}

	@Test(.timeLimit(.minutes(1)))
	func aFailedImportDoesNotRejectOfficialArtworkInFlight() async throws {
		let fixture = try makeCustomizationController(dataLoader: { _ in Data("no image".utf8) })
		defer { fixture.temporary.remove() }
		let generation = fixture.controller.customArtworkGeneration

		fixture.controller.applyCustomArtwork(
			from: fixture.temporary.url.appending(path: "broken.png"))
		await waitForCondition { fixture.controller.lifecycle.state.presentation.failure != nil }

		#expect(fixture.controller.customArtworkGeneration == generation)
	}
}
