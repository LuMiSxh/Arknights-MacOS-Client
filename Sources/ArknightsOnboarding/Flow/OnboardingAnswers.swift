// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore

nonisolated enum GamePlacementAnswer: CaseIterable, Sendable {
	case fullscreen
	case window
}

// The setup assistant's display questions. Every answer lets the launcher size the game for
// the current screen, so players never have to calculate resolutions.
nonisolated struct GameDisplayAnswers: Equatable, Sendable {
	var placement: GamePlacementAnswer
	var windowSize: WindowSizeAnswer
	var rendering: GameRenderingMode
	var frameRateLimit: GameFrameRateLimit

	static let recommended = GameDisplayAnswers(
		placement: .fullscreen, rendering: .retina,
		frameRateLimit: GameLaunchOptions.default.frameRateLimit)

	init(
		placement: GamePlacementAnswer, windowSize: WindowSizeAnswer = .preset(.fillScreen),
		rendering: GameRenderingMode,
		frameRateLimit: GameFrameRateLimit = GameLaunchOptions.default.frameRateLimit
	) {
		self.placement = placement
		self.windowSize = windowSize
		self.rendering = rendering
		self.frameRateLimit = frameRateLimit
	}

	// Reads the answers back from saved options, so returning to setup shows earlier choices.
	init(_ options: GameLaunchOptions, screen: GameScreenMetrics?) {
		placement = options.displayMode == .fullscreen ? .fullscreen : .window
		windowSize = WindowSizeAnswer(options.windowSize, on: screen)
		rendering = options.renderingMode
		frameRateLimit = options.frameRateLimit
	}

	@MainActor
	static func applyRecommendation(
		to preferences: ArknightsPreferences, on screen: GameScreenMetrics, isRerun: Bool
	) {
		// Stored options count as chosen, even when they equal the default again.
		guard !isRerun, !preferences.hasSavedLaunchOptions else { return }
		preferences.launchOptions = recommended.applied(
			to: preferences.launchOptions, screen: screen)
	}

	// The window-size answers to offer: every preset, plus the current size when it is custom.
	var offeredWindowSizes: [WindowSizeAnswer] {
		let presets = GameWindowSizeChoice.allCases.map(WindowSizeAnswer.preset)
		guard case .custom = windowSize else { return presets }
		return presets + [windowSize]
	}

	// Applies the answers and keeps every unrelated launch option.
	func applied(to base: GameLaunchOptions, screen: GameScreenMetrics) -> GameLaunchOptions {
		var options = base
		options.usesGameSettings = false
		options.renderingMode = rendering
		options.frameRateLimit = frameRateLimit
		switch placement {
		case .window:
			options.displayMode = .windowed
			options.windowSize = windowSize.size(on: screen)
		case .fullscreen:
			// Native is pixel-exact on every display; the official resolution stays as the
			// fallback for older launchers.
			options.displayMode = .fullscreen
			options.fullscreenResolution = .native
			options.resolution = screen.fullscreenResolution
		}
		return options
	}
}

extension GamePlacementAnswer {
	var answer: OnboardingAnswer<GamePlacementAnswer> {
		switch self {
		case .fullscreen:
			OnboardingAnswer(
				value: self, title: "Fullscreen", detail: "Uses the whole display.",
				systemImage: "arrow.up.left.and.arrow.down.right", isRecommended: true)
		case .window:
			OnboardingAnswer(
				value: self, title: "Windowed", detail: "Resizable window beside other apps.",
				systemImage: "macwindow")
		}
	}
}

// A preset, or a custom size set in Settings that matches no preset. Setup keeps a custom size
// unless the player picks a preset.
nonisolated enum WindowSizeAnswer: Hashable, Sendable {
	case preset(GameWindowSizeChoice)
	case custom(GameDisplaySize)

	init(_ size: GameDisplaySize, on screen: GameScreenMetrics?) {
		let preset = screen.flatMap { GameWindowSizeChoice.matching(size, on: $0) }
		self = preset.map { Self.preset($0) } ?? .custom(size)
	}

	func size(on screen: GameScreenMetrics) -> GameDisplaySize {
		switch self {
		case .preset(let choice): choice.size(on: screen)
		case .custom(let size): size
		}
	}
}

extension WindowSizeAnswer {
	// The title shows the window size on `screen`, for example "Compact · 1600 × 900".
	func answer(on screen: GameScreenMetrics?) -> OnboardingAnswer<WindowSizeAnswer> {
		switch self {
		case .preset(.fillScreen):
			OnboardingAnswer(
				value: self, title: "Fill screen",
				systemImage: "rectangle.inset.filled", isRecommended: true)
		case .preset(.leaveRoom):
			OnboardingAnswer(
				value: self,
				title: screen.map {
					LocalizedStringResource(
						"Compact · \(size(on: $0).displayName)",
						comment:
							"%1$@ is the compact window size in points (e.g. 'Compact · 1600 × 900')."
					)
				} ?? "Compact",
				systemImage: "rectangle.split.2x1")
		case .custom(let size):
			OnboardingAnswer(
				value: self,
				title: LocalizedStringResource(
					"Custom · \(size.displayName)",
					comment:
						"%1$@ is the custom window size in points (e.g. 'Custom · 1280 × 720')."
				),
				systemImage: "slider.horizontal.3")
		}
	}
}

extension LauncherAfterLaunchBehavior {
	var answer: OnboardingAnswer<LauncherAfterLaunchBehavior> {
		switch self {
		case .keepOpen:
			OnboardingAnswer(
				value: self, title: "Keep open",
				detail: "Leaves the launcher open behind the game.",
				systemImage: "macwindow", isRecommended: true)
		case .hide:
			OnboardingAnswer(
				value: self, title: "Hide",
				detail:
					"Moves controls to the menu bar while playing and reopens when the game closes.",
				systemImage: "menubar.rectangle")
		case .hideAndQuit:
			OnboardingAnswer(
				value: self, title: "Hide and quit",
				detail: "Moves controls to the menu bar and quits when the game closes.",
				systemImage: "xmark.circle")
		}
	}
}
