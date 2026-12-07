// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import SwiftUI

struct OnboardingDisplayView: View {
	@Bindable var preferences: LauncherPreferencesController
	let lifecycle: LauncherLifecycleStore
	@Environment(\.launcherTheme) private var theme

	var body: some View {
		OnboardingPage(
			step: .display,
			subtitle: "The launcher sets the resolution for this screen"
		) {
			OnboardingQuestion(
				question: "Display mode",
				answers: GamePlacementAnswer.allCases.map(\.answer),
				selection: answerBinding(\.placement),
				isDisabled: isLocked
			)
			if answers.placement == .window {
				OnboardingQuestion(
					question: "Window size",
					answers: answers.offeredWindowSizes.map {
						$0.answer(on: gameScreen)
					},
					selection: answerBinding(\.windowSize),
					isDisabled: isLocked
				)
			}
			OnboardingMoreOptions {
				OnboardingQuestion(
					question: "Rendering",
					answers: GameRenderingMode.allCases.map(\.answer),
					selection: answerBinding(\.rendering),
					isDisabled: isLocked
				)
				OnboardingQuestion(
					question: "Frame rate limit",
					answers: GameFrameRateLimit.allCases.map(\.answer),
					selection: answerBinding(\.frameRateLimit),
					isDisabled: isLocked,
					footnote: "Lower limits save battery."
				)
				// The runtime reports pointer support only while launching, so the question is always
				// shown; a runtime without it falls back to the game's own cursor at launch.
				OnboardingQuestion(
					question: "Cursor",
					answers: PointerAnswer.allCases.map(\.answer),
					selection: pointerBinding,
					isDisabled: isLocked
				)
			}
			Text(displaySummary)
				.font(.callout)
				.foregroundStyle(theme.textSecondary)
				.fixedSize(horizontal: false, vertical: true)
				.padding(.horizontal, LauncherTokens.Spacing.panel)
				.onAppear(perform: applyRecommendedAnswers)
		}
	}

	private var isLocked: Bool { lifecycle.activity.isGameActive }

	private var displaySummary: String {
		let placement =
			switch (answers.placement, answers.windowSize) {
			case (.window, .preset(.fillScreen)): "Windowed, fill screen"
			case (.window, .preset(.leaveRoom)): "Windowed, compact"
			case (.window, .custom(let size)): "Windowed, \(size.displayName)"
			case (.fullscreen, _): "Fullscreen"
			}
		let rendering =
			switch answers.rendering {
			case .retina: "Retina"
			case .metalFX: "MetalFX"
			case .standard: "Standard"
			}
		let frameRate = answers.frameRateLimit.displayName + " limit"
		return "\(placement), \(rendering), \(frameRate). Change this in Settings → Game."
	}

	/// The screen the game opens on, which sets the window size presets.
	private var gameScreen: GameScreenMetrics? {
		GameScreenList.system().resolve(preferences.arknights.launchOptions.display)?.metrics
	}

	private var answers: GameDisplayAnswers {
		GameDisplayAnswers(preferences.arknights.launchOptions, screen: gameScreen)
	}

	private func answerBinding<Value>(
		_ keyPath: WritableKeyPath<GameDisplayAnswers, Value>
	) -> Binding<Value?> {
		Binding(
			get: { answers[keyPath: keyPath] },
			set: { value in
				guard let value, let screen = gameScreen else { return }
				var updated = answers
				updated[keyPath: keyPath] = value
				preferences.arknights.launchOptions = updated.applied(
					to: preferences.arknights.launchOptions, screen: screen)
			}
		)
	}

	private var pointerBinding: Binding<PointerAnswer?> {
		Binding(
			get: { preferences.pointerAnswer },
			set: { if let answer = $0 { preferences.pointerAnswer = answer } }
		)
	}

	// Untouched defaults start from the recommended answers. Players returning with in-game
	// display settings keep their window mode and rendering, but the launcher takes over sizing,
	// so the answers shown are the answers in effect. The pointer has no untouched marker, so it
	// is only recommended alongside untouched display defaults.
	private func applyRecommendedAnswers() {
		guard let screen = gameScreen else { return }
		let options = preferences.arknights.launchOptions
		if options == .default {
			preferences.arknights.launchOptions = GameDisplayAnswers.recommended.applied(
				to: options, screen: screen)
			preferences.pointerAnswer = .recommended
		} else if options.usesGameSettings {
			preferences.arknights.launchOptions = answers.applied(to: options, screen: screen)
		}
	}
}
