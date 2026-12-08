// SPDX-License-Identifier: MPL-2.0

import ArknightsCore

/// The steps setup asks while it sets up `games`: every shell step, plus the steps of the games
/// being set up. A game that is not being set up adds no step and writes no preference.
nonisolated struct OnboardingFlow: Sendable {
	let games: Set<Game>

	init(games: some Sequence<Game>) {
		self.games = Set(games)
	}

	var steps: [OnboardingStep] {
		OnboardingStep.allCases.filter { step in
			switch step.scope {
			case .shell: true
			case .game(let game): games.contains(game)
			}
		}
	}

	/// The first game step, where setup starts when the game is not installed yet.
	var firstGameStep: OnboardingStep? {
		steps.first { $0.scope.game != nil }
	}

	func next(after step: OnboardingStep) -> OnboardingStep? {
		neighbor(of: step, offset: 1)
	}

	func previous(before step: OnboardingStep) -> OnboardingStep? {
		neighbor(of: step, offset: -1)
	}

	/// Where setup opens after the system check. A saved step holds unless the game is not
	/// installed yet, which asks the game steps again from their first step.
	func resumeStep(saved: OnboardingStep?, gameIsInstalled: Bool) -> OnboardingStep {
		let candidates = steps.filter { $0 != .welcome }
		let fallback = firstGameStep ?? candidates.first ?? .finish
		guard let saved, candidates.contains(saved) else { return fallback }
		guard
			!gameIsInstalled,
			let firstGameStep,
			let savedIndex = candidates.firstIndex(of: saved),
			let gameIndex = candidates.firstIndex(of: firstGameStep),
			savedIndex > gameIndex
		else { return saved }
		return firstGameStep
	}

	private func neighbor(of step: OnboardingStep, offset: Int) -> OnboardingStep? {
		let steps = steps
		guard let index = steps.firstIndex(of: step) else { return nil }
		let neighbor = index + offset
		guard steps.indices.contains(neighbor) else { return nil }
		return steps[neighbor]
	}
}
