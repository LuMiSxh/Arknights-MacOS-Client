// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsTestSupport
import Foundation
import Testing
import YouTubePlayerKit

@testable import ArknightsAudio

@MainActor
struct BackgroundMusicControllerTests {
	@Test(arguments: [false, true])
	func aMusicURLChangedWhilePausedWaitsForPlay(throughAGame: Bool) async throws {
		let fixture = try MusicFixture()
		defer { fixture.remove() }
		let controller = fixture.controller
		controller.settings.playsLauncherMusic = true
		controller.currentSource = .video(id: "test")
		controller.playbackState = .playing
		controller.togglePlayback()
		await waitForCondition { fixture.fake.count("pause") == 1 }

		if throughAGame { controller.gameActivityDidChange(to: .testRunningGame()) }
		controller.settings.launcherMusicURL = "https://www.youtube.com/watch?v=replacement"
		if throughAGame {
			controller.gameActivityDidChange(to: .idle)
		} else {
			controller.sourceDidChange()
		}
		for _ in 0..<50 { await Task.yield() }

		#expect(fixture.fake.count("load") == 0)
		#expect(fixture.fake.count("play") == 0)

		controller.togglePlayback()
		await waitForCondition { fixture.fake.count("play") == 1 }

		#expect(fixture.fake.count("load") == 1)
		#expect(controller.currentSource == .video(id: "replacement"))
	}

	@Test
	func pausingWhileANewSourceLoadsKeepsItPaused() async throws {
		let fixture = try MusicFixture()
		defer { fixture.remove() }
		let controller = fixture.controller
		controller.settings.playsLauncherMusic = true
		// A video starts as soon as it is loaded; a playlist waits for its cued event.
		controller.settings.launcherMusicURL = "https://www.youtube.com/watch?v=replacement"
		controller.enabledDidChange(to: true)
		controller.playbackState = .playing
		controller.togglePlayback()
		for _ in 0..<50 { await Task.yield() }

		#expect(fixture.fake.count("load") == 1)
		#expect(fixture.fake.count("play") == 0)
	}

	@Test
	func newerPlayIntentIgnoresALatePausedStateFromThePreviousRequest() throws {
		let fixture = try MusicFixture()
		defer { fixture.remove() }
		let controller = fixture.controller

		let player = YouTubePlayer(source: .video(id: "test"))
		controller.player = player
		let pauseOperation = controller.beginOperation(.playbackChange(.paused))
		controller.expectPlayback(.paused)
		controller.finishOperation(pauseOperation)

		let playOperation = controller.beginOperation(.playbackChange(.playing))
		controller.expectPlayback(.playing)
		controller.finishOperation(playOperation)
		controller.playbackState = .paused
		controller.reconcilePlaybackIntent(with: .paused)

		#expect(controller.playbackIntent == .playing)
		#expect(controller.isPlaying)

		controller.playbackState = .buffering
		controller.reconcilePlaybackIntent(with: .buffering)
		#expect(controller.playbackIntent == nil)
		#expect(controller.isPlaying)
	}
}
