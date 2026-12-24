// SPDX-License-Identifier: MPL-2.0

import ArknightsTestSupport
import CoreGraphics
import Foundation
import Testing

@testable import ArknightsCore
@testable import ArknightsOnboarding

@MainActor
struct OnboardingDisplayRecommendationTests {
	private static let screen = GameScreenMetrics(
		visibleSize: CGSize(width: 1512, height: 944),
		pixelSize: CGSize(width: 3024, height: 1964))

	enum History: CaseIterable {
		case neverSaved, usesGameSettings, changedBackToDefault
	}

	@Test(arguments: History.allCases, [false, true])
	func onlyAnUnchosenFirstSetupGetsTheRecommendation(history: History, isRerun: Bool) throws {
		let storage = try TemporaryDirectory("OnboardingDisplayRecommendationTests")
		defer { storage.remove() }
		let (defaults, suiteName) = makeIsolatedDefaults("OnboardingDisplayRecommendationTests")
		defer { defaults.removePersistentDomain(forName: suiteName) }
		let controller = LauncherPreferencesController(
			store: LauncherPreferencesStore(
				defaults: defaults, themeCacheURL: storage.url.appending(path: "theme.json")))
		let preferences = controller.arknights
		switch history {
		case .neverSaved:
			break
		case .usesGameSettings:
			preferences.launchOptions.usesGameSettings = true
		case .changedBackToDefault:
			preferences.launchOptions.usesGameSettings = true
			preferences.launchOptions.usesGameSettings = false
		}
		let before = preferences.launchOptions

		GameDisplayAnswers.applyRecommendation(
			to: preferences, on: Self.screen, isRerun: isRerun)

		var expected = before
		if history == .neverSaved, !isRerun {
			expected.displayMode = .fullscreen
			expected.fullscreenResolution = .native
			expected.resolution = Self.screen.fullscreenResolution
		}
		#expect(preferences.launchOptions == expected)
	}
}
