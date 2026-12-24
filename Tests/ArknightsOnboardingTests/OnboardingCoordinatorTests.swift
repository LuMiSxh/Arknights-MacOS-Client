// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsOnboarding

@MainActor
struct OnboardingCoordinatorTests {
	@Test
	func stepSavedOnTheOldRuntimeStepResumesOnInstall() {
		let (defaults, suiteName) = makeIsolatedDefaults("OnboardingCoordinatorTests")
		defer { defaults.removePersistentDomain(forName: suiteName) }
		defaults.set(16, forKey: "onboarding.currentStep")
		#expect(OnboardingProgressStore(defaults: defaults).savedStep == .install)
	}

	@Test(arguments: [
		("launcher update available", true),
		("launcher update check failed", false),
	])
	func launcherUpdateGateControlsSetupAndSkip(
		caseLabel: String,
		updateIsAvailable: Bool
	) async {
		let (defaults, suiteName) = makeIsolatedDefaults("OnboardingCoordinatorTests")
		defer { defaults.removePersistentDomain(forName: suiteName) }
		let store = OnboardingProgressStore(defaults: defaults)
		let coordinator = OnboardingCoordinator(store: store)
		var intelChecks = 0
		await coordinator.startIfNeeded(
			isDeveloperMode: false,
			isOnboardingPreview: false,
			gameIsInstalled: false,
			checkForUpdates: {
				updateIsAvailable ? .updateAvailable("0.5.0") : .failed
			},
			checkIntelTranslation: {
				intelChecks += 1
				return .available
			}
		)
		#expect(intelChecks == (updateIsAvailable ? 0 : 1), Comment(rawValue: caseLabel))
		coordinator.advance()
		#expect(
			coordinator.step == (updateIsAvailable ? .server : .install),
			Comment(rawValue: caseLabel)
		)
		coordinator.skip()
		if updateIsAvailable {
			#expect(coordinator.step == .server, Comment(rawValue: caseLabel))
		} else {
			#expect(!coordinator.isPresented, Comment(rawValue: caseLabel))
			#expect(!store.needsOnboarding, Comment(rawValue: caseLabel))
		}

		#expect(
			coordinator.intelTranslationState
				== (updateIsAvailable ? .waitingForLauncherCheck : .available),
			Comment(rawValue: caseLabel))
		#expect(coordinator.isPresented == updateIsAvailable, Comment(rawValue: caseLabel))
		#expect(store.needsOnboarding == updateIsAvailable, Comment(rawValue: caseLabel))
	}

	@Test(.timeLimit(.minutes(1)))
	func retryDuringPendingCheckWinsOverStaleResult() async {
		let (defaults, suiteName) = makeIsolatedDefaults("OnboardingCoordinatorTests")
		defer { defaults.removePersistentDomain(forName: suiteName) }
		let coordinator = OnboardingCoordinator(
			store: OnboardingProgressStore(defaults: defaults))
		var staleCheck: CheckedContinuation<LauncherUpdateCheckOutcome, Never>?
		let staleCheckStarted = Signal()
		var intelChecks = 0

		let first = Task {
			await coordinator.startIfNeeded(
				isDeveloperMode: false,
				isOnboardingPreview: false,
				gameIsInstalled: true,
				checkForUpdates: {
					await withCheckedContinuation { continuation in
						staleCheck = continuation
						staleCheckStarted.fire()
					}
				},
				checkIntelTranslation: {
					intelChecks += 1
					return .available
				}
			)
		}
		await staleCheckStarted.wait()

		await coordinator.retryUpdateCheck(
			{ .current },
			checkIntelTranslation: {
				intelChecks += 1
				return .available
			})
		staleCheck?.resume(returning: .updateAvailable("9.9.9"))
		await first.value

		#expect(coordinator.updateState == .current)
		#expect(coordinator.intelTranslationState == .available)
		#expect(intelChecks == 1)
	}

	@Test
	func requiredSetupCannotBeSkippedUntilFinished() async {
		let (defaults, suiteName) = makeIsolatedDefaults("OnboardingCoordinatorTests")
		defer { defaults.removePersistentDomain(forName: suiteName) }
		defaults.set(1, forKey: "onboarding.completedSchemaVersion")
		let store = OnboardingProgressStore(defaults: defaults)
		let coordinator = OnboardingCoordinator(store: store)

		await coordinator.startIfNeeded(
			isDeveloperMode: false,
			isOnboardingPreview: false,
			gameIsInstalled: true,
			checkForUpdates: { .current },
			checkIntelTranslation: { .available }
		)
		#expect(coordinator.requiredSchema == 4)

		coordinator.skip()
		#expect(coordinator.isPresented)
		#expect(store.needsOnboarding)

		coordinator.finish()
		#expect(!store.needsOnboarding)
		#expect(store.pendingRequiredSchema == nil)
	}

	@Test
	func rerunQuitMidwayResumesAsASkippableRerun() async {
		let (defaults, suiteName) = makeIsolatedDefaults("OnboardingCoordinatorTests")
		defer { defaults.removePersistentDomain(forName: suiteName) }
		let store = OnboardingProgressStore(defaults: defaults)
		store.complete()
		await OnboardingCoordinator(store: store).restart(
			gameIsInstalled: true,
			checkForUpdates: { .current },
			checkIntelTranslation: { .available }
		)

		let relaunched = OnboardingCoordinator(store: store)
		await relaunched.startIfNeeded(
			isDeveloperMode: false,
			isOnboardingPreview: false,
			gameIsInstalled: true,
			checkForUpdates: { .current },
			checkIntelTranslation: { .available }
		)

		#expect(relaunched.isPresented)
		#expect(relaunched.isRerun)
		#expect(relaunched.requiredSchema == nil)
	}

	@Test
	func setupCompletesAcrossServerInstallAndPreferences() async {
		let (defaults, suiteName) = makeIsolatedDefaults("OnboardingCoordinatorTests")
		defer { defaults.removePersistentDomain(forName: suiteName) }
		let store = OnboardingProgressStore(defaults: defaults)
		let coordinator = OnboardingCoordinator(store: store)

		await coordinator.startIfNeeded(
			isDeveloperMode: false,
			isOnboardingPreview: false,
			gameIsInstalled: false,
			checkForUpdates: { .current },
			checkIntelTranslation: { .available }
		)
		#expect(coordinator.steps == [.server, .install, .preferences])
		#expect(coordinator.step == .server)

		coordinator.advance()
		#expect(coordinator.step == .install)

		coordinator.advance()
		#expect(coordinator.step == .preferences)

		coordinator.advance()
		#expect(!coordinator.isPresented)
		#expect(!store.needsOnboarding)
	}
}
