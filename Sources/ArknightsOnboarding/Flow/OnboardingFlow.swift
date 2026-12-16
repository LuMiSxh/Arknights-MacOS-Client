// SPDX-License-Identifier: MPL-2.0

import ArknightsCore

/// The steps setup asks, in display order: Server, Install, then Preferences.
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

	/// Where setup opens after Server confirms the launcher is up to date. A saved step holds
	/// unless the game is not installed yet, which resumes at Install.
	func resumeStep(saved: OnboardingStep?, gameIsInstalled: Bool) -> OnboardingStep {
		guard let saved, saved != .server else { return .install }
		if !gameIsInstalled, saved == .preferences {
			return .install
		}
		return saved
	}

	private func neighbor(of step: OnboardingStep, offset: Int) -> OnboardingStep? {
		let steps = steps
		guard let index = steps.firstIndex(of: step) else { return nil }
		let neighbor = index + offset
		guard steps.indices.contains(neighbor) else { return nil }
		return steps[neighbor]
	}
}
