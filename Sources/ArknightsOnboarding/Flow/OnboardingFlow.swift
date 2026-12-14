// SPDX-License-Identifier: MPL-2.0

import ArknightsCore

/// The steps setup asks: every shell step, plus the game steps.
nonisolated struct OnboardingFlow: Sendable {
	var steps: [OnboardingStep] { OnboardingStep.allCases }

	/// The first game step, where setup starts when the game is not installed yet.
	var firstGameStep: OnboardingStep? {
		steps.first { $0.scope == .game }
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
