// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsCustomization
import ArknightsDesignSystem
import SwiftUI

struct OnboardingPreferencesView: View {
	@Environment(\.launcherTheme) private var theme
	private enum ArtworkAction: Hashable {
		case serverArtwork, launcherArtwork, preset, ownImage
	}

	@Bindable var preferences: LauncherPreferencesController
	let gamePreferences: ArknightsPreferences
	let customization: CustomizationController
	let lifecycle: LauncherLifecycleStore
	let resetArtwork: @MainActor () -> Void
	let browseArtwork: @MainActor () -> Void

	var body: some View {
		OnboardingPage(
			step: .preferences,
			subtitle: "Customize the essentials while your download finishes"
		) {
			OnboardingQuestion(
				question: "Display mode",
				answers: GamePlacementAnswer.allCases.map(\.answer),
				selection: displayBinding(\.placement),
				isDisabled: isDisplayLocked
			)

			if displayAnswers.placement == .window {
				OnboardingQuestion(
					question: "Window size",
					answers: displayAnswers.offeredWindowSizes.map {
						$0.answer(on: gameScreen)
					},
					selection: displayBinding(\.windowSize),
					isDisabled: isDisplayLocked
				)
			}

			OnboardingQuestion(
				question: "Artwork",
				actions: [
					OnboardingAnswer(
						value: ArtworkAction.serverArtwork, title: "Server artwork",
						detail: "Official artwork for your server.",
						systemImage: "globe", action: resetArtwork),
					OnboardingAnswer(
						value: .launcherArtwork, title: "Launcher artwork",
						detail: "Amiya and Perlica, commissioned for Arknights Client.",
						systemImage: "app.badge", action: customization.applyLauncherArtwork),
					OnboardingAnswer(
						value: .preset, title: "Pick a preset…",
						detail: "Browse ready-made artwork.",
						systemImage: "square.grid.2x2", action: browseArtwork),
					OnboardingAnswer(
						value: .ownImage, title: "Choose Image…",
						systemImage: "photo.badge.plus", action: customization.chooseCustomArtwork),
				]
			) {
				artworkPreview
			}

			SettingsPanel(title: "Music") {
				OnboardingToggleRow(
					title: "Launcher music",
					detail: "YouTube playlist. Pauses while the game runs.",
					isOn: $preferences.playsLauncherMusic
				)
			}

			OnboardingQuestion(
				question: "After launching",
				answers: LauncherAfterLaunchBehavior.allCases.map(\.answer),
				selection: afterLaunchBinding
			)

			Text(
				"\(displaySummary) Adjust updates, reminders, screenshots, Discord, and more anytime in Settings.",
				comment:
					"%1$@ is the formatted display summary sentence (e.g. 'Windowed, fill screen, Retina, 120 FPS limit.')."
			)
			.font(.callout)
			.foregroundStyle(theme.textSecondary)
			.fixedSize(horizontal: false, vertical: true)
			.padding(.horizontal, LauncherTokens.Spacing.panel)
			.onAppear(perform: applyRecommendedDisplayAnswers)
		}
	}

	private var isDisplayLocked: Bool { lifecycle.activity.isGameActive }

	private var gameScreen: GameScreenMetrics? {
		GameScreenList.system().resolve(gamePreferences.launchOptions.display)?.metrics
	}

	private var displayAnswers: GameDisplayAnswers {
		GameDisplayAnswers(gamePreferences.launchOptions, screen: gameScreen)
	}

	private var displaySummary: String {
		let placement =
			switch (displayAnswers.placement, displayAnswers.windowSize) {
			case (.window, .preset(.fillScreen)):
				String(localized: "Windowed, fill screen")
			case (.window, .preset(.leaveRoom)):
				String(localized: "Windowed, compact")
			case (.window, .custom(let size)):
				String(
					localized: "Windowed, \(size.displayName)",
					comment: "%1$@ is a custom window size in points (e.g. 'Windowed, 1280 × 720')."
				)
			case (.fullscreen, _):
				String(localized: "Fullscreen")
			}
		let rendering =
			switch displayAnswers.rendering {
			case .retina: "Retina"
			case .metalFX: "MetalFX"
			case .standard: String(localized: "Standard")
			}
		let limit = displayAnswers.frameRateLimit.displayName
		return String(
			localized: "\(placement), \(rendering), \(limit) limit.",
			comment:
				"Display setup summary: %1$@ is window mode (e.g. 'Windowed, fill screen'), %2$@ is rendering mode (e.g. 'Retina'), %3$@ is frame rate cap (e.g. '120 FPS')."
		)
	}

	private func displayBinding<Value>(
		_ keyPath: WritableKeyPath<GameDisplayAnswers, Value>
	) -> Binding<Value?> {
		Binding(
			get: { displayAnswers[keyPath: keyPath] },
			set: { value in
				guard let value, let screen = gameScreen else { return }
				var updated = displayAnswers
				updated[keyPath: keyPath] = value
				gamePreferences.launchOptions = updated.applied(
					to: gamePreferences.launchOptions, screen: screen)
			}
		)
	}

	private var afterLaunchBinding: Binding<LauncherAfterLaunchBehavior?> {
		Binding(
			get: { preferences.afterLaunchBehavior },
			set: { behavior in
				if let behavior { preferences.afterLaunchBehavior = behavior }
			}
		)
	}

	private func applyRecommendedDisplayAnswers() {
		guard let screen = gameScreen else { return }
		if gamePreferences.launchOptions == .default {
			gamePreferences.launchOptions = GameDisplayAnswers.recommended.applied(
				to: gamePreferences.launchOptions, screen: screen)
		} else if gamePreferences.launchOptions.usesGameSettings {
			gamePreferences.launchOptions = displayAnswers.applied(
				to: gamePreferences.launchOptions, screen: screen)
		}
	}

	private var artworkPreview: some View {
		Group {
			if let artwork = customization.heroArtwork {
				Image(nsImage: artwork)
					.resizable()
					.scaledToFill()
					.accessibilityLabel("Current launcher artwork")
			} else {
				ZStack {
					theme.controlFill
					Image(systemName: "photo")
						.font(.title2)
						.foregroundStyle(theme.textTertiary)
						.accessibilityHidden(true)
				}
			}
		}
		.frame(maxWidth: .infinity)
		.frame(height: 132)
		.clipped()
		.clipShape(.rect(cornerRadius: LauncherTokens.Radius.panel))
		.overlay {
			RoundedRectangle(cornerRadius: LauncherTokens.Radius.panel)
				.strokeBorder(theme.hairline, lineWidth: 1)
		}
	}
}
