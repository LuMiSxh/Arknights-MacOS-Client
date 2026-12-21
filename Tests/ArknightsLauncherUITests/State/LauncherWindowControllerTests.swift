// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsGameRuntime
@testable import ArknightsLauncherUI

@MainActor
struct LauncherWindowControllerTests {
	@Test(arguments: LauncherAfterLaunchBehavior.allCases)
	func afterLaunchBehaviorAppliesOnceGameWindowIsVisibleAndHandlesCleanExit(
		behavior: LauncherAfterLaunchBehavior
	) {
		let fixture = WindowControllerFixture(startsHeadless: false)
		fixture.settings.afterLaunchBehavior = behavior
		let sessionID = UUID()

		// Window stays visible while Wine is preparing and starting.
		fixture.lifecycle.simulateActivity(.preparingGame(sessionID: sessionID))
		fixture.lifecycle.simulateActivity(
			.launchingGame(sessionID: sessionID, processIdentifier: 101))
		#expect(fixture.controller.isMainWindowVisible)
		#expect(!fixture.controller.isHeadless)

		fixture.lifecycle.simulateActivity(
			.runningGame(sessionID: sessionID, processIdentifier: 101))
		let expectedHidden = behavior != .keepOpen
		#expect(fixture.controller.isHeadless == expectedHidden)
		#expect(fixture.controller.showsMenuBarItem == expectedHidden)
		#expect(fixture.controller.isMainWindowVisible == !expectedHidden)
		if expectedHidden {
			#expect(fixture.activationPolicies.last == false)
		}

		fixture.lifecycle.simulateActivity(.idle)
		fixture.controller.gameSessionDidEnd(
			GameSessionEndOutcome(sessionID: sessionID, hadFailure: false))

		switch behavior {
		case .keepOpen:
			#expect(fixture.controller.isMainWindowVisible)
			#expect(fixture.quitCount == 0)
		case .hide:
			#expect(fixture.controller.isMainWindowVisible)
			#expect(!fixture.controller.isHeadless)
			#expect(fixture.activationPolicies.last == true)
			#expect(fixture.quitCount == 0)
		case .hideAndQuit:
			#expect(fixture.quitCount == 1)
		}
	}

	@Test
	func autoHideDoesNotCloseWindowWhileModalSheetIsPresented() {
		let fixture = WindowControllerFixture(startsHeadless: false)
		fixture.settings.afterLaunchBehavior = .hideAndQuit
		fixture.hasBlockingModal = true
		let sessionID = UUID()

		fixture.lifecycle.simulateActivity(
			.runningGame(sessionID: sessionID, processIdentifier: 202))

		#expect(fixture.controller.isMainWindowVisible)
		#expect(!fixture.controller.isHeadless)
		#expect(fixture.closeCount == 0)
	}

	@Test
	func crashDuringHideAndQuitReopensLauncherInsteadOfQuitting() {
		let fixture = WindowControllerFixture(startsHeadless: false)
		fixture.settings.afterLaunchBehavior = .hideAndQuit
		let sessionID = UUID()

		fixture.lifecycle.simulateActivity(
			.runningGame(sessionID: sessionID, processIdentifier: 303))
		#expect(fixture.controller.isHeadless)

		fixture.lifecycle.simulateActivity(.idle)
		fixture.controller.gameSessionDidEnd(
			GameSessionEndOutcome(sessionID: sessionID, hadFailure: true))

		#expect(fixture.quitCount == 0)
		#expect(fixture.controller.isMainWindowVisible)
		#expect(!fixture.controller.isHeadless)
		#expect(fixture.activationPolicies.last == true)
	}

	@Test
	func reopeningLauncherDuringSessionCancelsAutoQuitOnCleanExit() {
		let fixture = WindowControllerFixture(startsHeadless: true)
		let sessionID = UUID()
		fixture.controller.completeHeadlessStartup(launched: true)
		fixture.lifecycle.simulateActivity(
			.runningGame(sessionID: sessionID, processIdentifier: 404))

		fixture.controller.revealLauncher(openSettings: true)
		#expect(fixture.controller.isMainWindowVisible)
		#expect(!fixture.controller.isHeadless)
		#expect(fixture.settingsOpenCount == 1)

		fixture.lifecycle.simulateActivity(.idle)
		fixture.controller.gameSessionDidEnd(
			GameSessionEndOutcome(sessionID: sessionID, hadFailure: false))

		#expect(fixture.quitCount == 0)
		#expect(fixture.controller.isMainWindowVisible)
	}

	@Test
	func manuallyClosingWindowDuringGameplayEntersHeadlessModeAndIgnoresStaleClose() {
		let fixture = WindowControllerFixture(startsHeadless: false)
		fixture.settings.afterLaunchBehavior = .keepOpen
		let sessionID = UUID()
		let staleWindowID = fixture.windowID

		fixture.lifecycle.simulateActivity(
			.runningGame(sessionID: sessionID, processIdentifier: 505))
		// Manually closing the window while the game runs transitions to the menu bar.
		fixture.controller.mainWindowDidClose(instanceID: staleWindowID)

		#expect(fixture.controller.isHeadless)
		#expect(fixture.controller.keepsApplicationAliveWithoutWindows)
		#expect(fixture.activationPolicies.last == false)

		// Reopening creates a new window instance; a stale close from the old ID is ignored.
		fixture.controller.revealLauncher()
		fixture.controller.mainWindowDidClose(instanceID: staleWindowID)
		#expect(fixture.controller.isMainWindowVisible)
		#expect(!fixture.controller.isHeadless)
	}

	@Test
	func headlessStartupFallbackOpensWindowEvenWhenSceneRegistersAfterFallback() {
		let fixture = WindowControllerFixture(
			startsHeadless: true, registerActionsImmediately: false)
		#expect(fixture.controller.isHeadless)
		#expect(fixture.controller.keepsApplicationAliveWithoutWindows)

		fixture.controller.completeHeadlessStartup(launched: false)
		#expect(!fixture.controller.isHeadlessStartupInProgress)
		#expect(!fixture.controller.isHeadless)
		#expect(fixture.openCount == 0)

		fixture.registerActions()
		#expect(fixture.openCount == 1)
		#expect(fixture.controller.isMainWindowVisible)
	}

	@Test
	func skipLauncherStartupHonorsOptionKeyAndOnboardingAndFallsBackWhenNotInstalled() async {
		let api = ConfigurationRefreshAPI(outcomes: [.success])
		let installer = ControllableInstaller()

		let optionHeldModel = makeModel(
			api: api, installer: installer, isOptionKeyPressed: true,
			preparePreferences: { preferences in
				preferences.set(true, for: LauncherPreferencesStore.Key.skipsLauncherOnStartup)
				preferences.defaults.set(
					AppConstants.Onboarding.schemaVersion,
					forKey: LauncherPreferencesStore.Key.onboardingCompletedSchemaVersion)
			})
		#expect(!optionHeldModel.windowController.startsHeadless)

		let onboardingModel = makeModel(
			api: api, installer: installer,
			preparePreferences: { preferences in
				preferences.set(true, for: LauncherPreferencesStore.Key.skipsLauncherOnStartup)
			})
		#expect(!onboardingModel.windowController.startsHeadless)

		let headlessFallbackModel = makeModel(
			api: api, installer: installer,
			preparePreferences: { preferences in
				preferences.set(true, for: LauncherPreferencesStore.Key.skipsLauncherOnStartup)
				preferences.defaults.set(
					AppConstants.Onboarding.schemaVersion,
					forKey: LauncherPreferencesStore.Key.onboardingCompletedSchemaVersion)
			})
		#expect(headlessFallbackModel.windowController.startsHeadless)
		_ = await headlessFallbackModel.waitForStartup()
		#expect(!headlessFallbackModel.windowController.isHeadlessStartupInProgress)
		#expect(!headlessFallbackModel.windowController.isHeadless)
		#expect(!headlessFallbackModel.arknights.gameSession.isLaunchPendingOrActive)
	}

	@Test
	func cancellingHeadlessAutoLaunchKeepsTheLauncherInTheMenuBar() async {
		let model = makeModel(
			api: ConfigurationRefreshAPI(outcomes: [.success]),
			installer: ControllableInstaller(),
			preparePreferences: { preferences in
				preferences.set(true, for: LauncherPreferencesStore.Key.skipsLauncherOnStartup)
				preferences.defaults.set(
					AppConstants.Onboarding.schemaVersion,
					forKey: LauncherPreferencesStore.Key.onboardingCompletedSchemaVersion)
			})

		model.windowController.cancelHeadlessAutoLaunch()
		_ = await model.waitForStartup()

		#expect(model.windowController.isHeadless)
		#expect(model.windowController.keepsApplicationAliveWithoutWindows)
		#expect(!model.arknights.gameSession.isLaunchPendingOrActive)
	}
}

@MainActor
private final class WindowControllerFixture {
	let lifecycle: LauncherLifecycleStore
	let settings: LauncherPreferencesController
	let controller: LauncherWindowController
	let defaultsSuite: String
	let defaults: UserDefaults
	var windowID = UUID()
	var openCount = 0
	var closeCount = 0
	var quitCount = 0
	var settingsOpenCount = 0
	var hasBlockingModal = false
	var activationPolicies: [Bool] = []

	init(startsHeadless: Bool, registerActionsImmediately: Bool = true) {
		let (defaults, suite) = makeIsolatedDefaults("LauncherWindowControllerTests")
		self.defaults = defaults
		defaultsSuite = suite
		let logURL = FileManager.default.temporaryDirectory.appending(
			path: "LauncherWindowControllerTests.\(UUID().uuidString).log")
		lifecycle = LauncherLifecycleStore(log: LauncherLog(fileURL: logURL))
		let store = LauncherPreferencesStore(
			defaults: defaults, themeCacheURL: makeUnusedThemeCacheURL())
		settings = LauncherPreferencesController(store: store, log: lifecycle.log)
		controller = LauncherWindowController(
			lifecycle: lifecycle, settings: settings, startsHeadless: startsHeadless)
		controller.applyActivationPolicy = { [weak self] isRegular in
			self?.activationPolicies.append(isRegular)
		}
		controller.hasBlockingModalPresentation = { [weak self] in
			self?.hasBlockingModal ?? false
		}
		controller.openSettingsInWindow = { [weak self] in
			self?.settingsOpenCount += 1
		}
		controller.requestApplicationQuit = { [weak self] in
			self?.quitCount += 1
		}
		if registerActionsImmediately {
			registerActions()
		}
		if !startsHeadless {
			controller.mainWindowDidAppear(instanceID: windowID)
		}
	}

	isolated deinit {
		defaults.removePersistentDomain(forName: defaultsSuite)
	}

	func registerActions() {
		controller.registerWindowActions(
			open: { [weak self] in
				guard let self else { return }
				openCount += 1
				windowID = UUID()
				controller.mainWindowDidAppear(instanceID: windowID)
			},
			close: { [weak self] in
				guard let self else { return }
				closeCount += 1
				controller.mainWindowDidClose(instanceID: windowID)
			}
		)
	}
}
