// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsAudio

@MainActor
struct BackgroundMusicGameSilencingTests {
	@Test(arguments: [false, true])
	func musicFadesBackInAfterTheGameExitsOnlyWhenNotPausedByTheUser(
		userPaused: Bool
	) async throws {
		let fixture = try MusicFixture()
		defer { fixture.remove() }
		let controller = fixture.controller
		controller.settings.playsLauncherMusic = true

		controller.gameActivityDidChange(to: .testRunningGame())
		await waitForCondition { fixture.fake.count("pause") == 1 }
		controller.phase = .silencedForGame(resumes: !userPaused)
		controller.gameActivityDidChange(to: .idle)
		for _ in 0..<50 { await Task.yield() }

		#expect(fixture.fake.count("play") == (userPaused ? 0 : 1))
	}

	@Test
	func aMusicURLChangedDuringTheGameIsLoadedAfterTheGameExits() async throws {
		let fixture = try MusicFixture()
		defer { fixture.remove() }
		let controller = fixture.controller
		controller.settings.playsLauncherMusic = true
		controller.currentSource = .video(id: "test")

		controller.gameActivityDidChange(to: .testRunningGame())
		await waitForCondition { fixture.fake.count("pause") == 1 }
		controller.settings.launcherMusicURL = "https://www.youtube.com/watch?v=replacement"
		controller.gameActivityDidChange(to: .idle)
		await waitForCondition { fixture.fake.count("load") == 1 }

		#expect(controller.currentSource == .video(id: "replacement"))
		#expect(fixture.fake.count("load") == 1)
	}

	@Test
	func launchStoppedBeforeTheGameWindowAppearsNeverTouchesTheMusic() async throws {
		let fixture = try MusicFixture()
		defer { fixture.remove() }
		let controller = fixture.controller
		controller.settings.playsLauncherMusic = true

		controller.gameActivityDidChange(to: .preparingGame(sessionID: UUID()))
		controller.gameActivityDidChange(
			to: .launchingGame(sessionID: UUID(), processIdentifier: 1)
		)
		controller.gameActivityDidChange(to: .idle)
		for _ in 0..<50 { await Task.yield() }

		#expect(fixture.fake.commands.isEmpty)
	}
}
