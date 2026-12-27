// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import Sparkle
import Testing

@testable import ArknightsClient
@testable import ArknightsLauncherUI

@MainActor
struct AppDelegateQuitTests {
	@Test(arguments: QuitScenario.allCases)
	func installingUpdateTerminationUsesTheQuitHandler(scenario: QuitScenario) {
		let fixture = QuitFixture()
		var dismissed = false
		fixture.termination.dismissPresentationForQuit = { dismissed = true }
		switch scenario {
		case .quitEvent:
			fixture.prepareUpdateInstallation()
		case .manualRetry:
			fixture.prepareUpdateInstallation()
			fixture.updater.userDriver.showInstallingUpdate(
				withApplicationTerminated: false
			) { [weak fixture] in
				fixture?.sendQuitEvent()
			}
			fixture.updater.userDriver.retryTerminationRequest()
		case .downloadPrompt:
			fixture.lifecycle.beginLauncherUpdate()
			fixture.updater.userDriver.showDownloadInitiated(cancellation: {})
		case .readyPrompt:
			fixture.lifecycle.beginLauncherUpdate()
			fixture.updater.userDriver.showReady(toInstallAndRelaunch: { _ in })
		case .updaterError:
			fixture.prepareUpdateInstallation()
			fixture.updater.userDriver.showUpdaterError(
				NSError(domain: "Test", code: 1), acknowledgement: {})
		case .cancelledDownload:
			fixture.prepareUpdateInstallation()
			fixture.updater.userDidCancelDownload(fixture.sparkle)
		case .abortedUpdate:
			fixture.prepareUpdateInstallation()
			fixture.updater.updater(
				fixture.sparkle, didAbortWithError: NSError(domain: "Test", code: 1))
		case .ordinaryQuitWithOpenSettings:
			fixture.termination.blockingPresentationForQuit = { .settings }
		case .ordinaryQuitWithoutPrompt:
			fixture.termination.blockingPresentationForQuit = { nil }
		case .ordinaryQuitDuringSparklePrompt:
			fixture.termination.blockingPresentationForQuit = { .update }
		}

		if scenario != .manualRetry { fixture.sendQuitEvent() }

		#expect(fixture.terminationCount == (scenario.terminates ? 1 : 0))
		if scenario == .cancelledDownload || scenario == .abortedUpdate {
			#expect(fixture.updater.installationID == nil)
		}
		if scenario == .ordinaryQuitWithOpenSettings { #expect(dismissed) }
	}

	@Test(arguments: [
		LauncherActivity.installing(id: UUID(), stage: .downloading),
		.maintaining(.clearingCache),
		.preparingGame(sessionID: UUID()),
		.launchingGame(sessionID: UUID(), processIdentifier: nil),
		.runningGame(sessionID: UUID(), processIdentifier: 42),
		.stoppingGame(sessionID: UUID(), processIdentifier: 42),
	])
	func installationWaitsForTheEntireActiveOperation(activity: LauncherActivity) {
		let fixture = QuitFixture()
		fixture.prepareUpdateInstallation()
		fixture.lifecycle.simulateActivity(activity)
		// The lifecycle gate must also hold when the update presentation is hidden.
		fixture.termination.blockingPresentationForQuit = { nil }
		fixture.updater.userDriver.showInstallingUpdate(withApplicationTerminated: false) {
			[weak fixture] in
			fixture?.sendQuitEvent()
		}

		fixture.sendQuitEvent()
		fixture.updater.userDriver.retryTerminationRequest()
		#expect(fixture.terminationCount == 0)

		fixture.lifecycle.simulateActivity(.idle)

		#expect(fixture.terminationCount == 1)
	}
	@Test(
		arguments: [
			(reason: nil, answer: true, asked: true, terminated: 1),
			(reason: nil, answer: false, asked: true, terminated: 0),
			(reason: AEKeyword(kAELogOut), answer: false, asked: false, terminated: 1),
			(reason: AEKeyword(kAEShutDown), answer: false, asked: false, terminated: 1),
		] as [(reason: AEKeyword?, answer: Bool, asked: Bool, terminated: Int)])
	func runningGameAsksOnlyBeforeUserInitiatedQuit(
		reason: AEKeyword?, answer: Bool, asked: Bool, terminated: Int
	) {
		let fixture = QuitFixture()
		var prompts = 0
		fixture.termination.blockingPresentationForQuit = { nil }
		fixture.termination.isGameRunning = { true }
		fixture.termination.confirmQuitWhileGameRuns = {
			prompts += 1
			return answer
		}

		fixture.sendQuitEvent(reason: reason)

		#expect(prompts == (asked ? 1 : 0))
		#expect(fixture.terminationCount == terminated)
	}

	@Test
	func systemLogoutIsNeverVetoedByLauncherPrompts() {
		let fixture = QuitFixture()
		fixture.lifecycle.beginLauncherUpdate()
		fixture.updater.userDriver.showDownloadInitiated(cancellation: {})
		fixture.termination.blockingPresentationForQuit = { .update }

		fixture.sendQuitEvent(reason: AEKeyword(kAELogOut))

		#expect(fixture.terminationCount == 1)
	}

	@Test
	func lastWindowCloseStaysAliveWhileGameIsActiveAndReopenRevealsLauncher() {
		let app = NSApplication.shared
		let suite = "AppDelegateQuitTests.\(UUID().uuidString)"
		let defaults = UserDefaults(suiteName: suite)!
		defer { defaults.removePersistentDomain(forName: suite) }
		let root = FileManager.default.temporaryDirectory.appending(
			path: "AppDelegateQuitTests.\(UUID().uuidString)", directoryHint: .isDirectory)
		defer { try? FileManager.default.removeItem(at: root) }
		let paths = AppPaths(
			applicationSupportDirectory: root.appending(
				path: "Support", directoryHint: .isDirectory),
			cachesDirectory: root.appending(path: "Caches", directoryHint: .isDirectory),
			libraryDirectory: root.appending(path: "Library", directoryHint: .isDirectory)
		)
		let preferences = LauncherPreferencesStore(
			defaults: defaults, themeCacheURL: paths.themeCache)
		preferences.set(false, for: LauncherPreferencesStore.Key.automaticGameUpdates)
		preferences.set(false, for: LauncherPreferencesStore.Key.automaticLauncherUpdates)
		preferences.set(false, for: LauncherPreferencesStore.Key.announcementsEnabled)
		preferences.set(true, for: LauncherPreferencesStore.Key.skipsLauncherOnStartup)
		defaults.set(
			AppConstants.Onboarding.schemaVersion,
			forKey: LauncherPreferencesStore.Key.onboardingCompletedSchemaVersion)
		let model = LauncherViewModel(paths: paths, preferences: preferences, arguments: [])
		let delegate = AppDelegate()
		delegate.attach(model: model)
		var opened = 0
		model.windowController.registerWindowActions(open: { opened += 1 }, close: {})

		#expect(!delegate.applicationShouldTerminateAfterLastWindowClosed(app))

		_ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: false)
		#expect(opened == 1)
		#expect(!model.windowController.isHeadless)
		#expect(delegate.applicationShouldTerminateAfterLastWindowClosed(app))
	}
}

enum QuitScenario: String, CaseIterable, Equatable, Sendable {
	case quitEvent
	case manualRetry
	case downloadPrompt
	case readyPrompt
	case updaterError
	case cancelledDownload
	case abortedUpdate
	case ordinaryQuitWithOpenSettings
	case ordinaryQuitWithoutPrompt
	case ordinaryQuitDuringSparklePrompt

	var terminates: Bool {
		switch self {
		case .quitEvent, .manualRetry, .ordinaryQuitWithOpenSettings, .ordinaryQuitWithoutPrompt:
			true
		default:
			false
		}
	}
}

@MainActor
private final class QuitFixture {
	let lifecycle: LauncherLifecycleStore
	let updater: LauncherUpdaterController
	let sparkle: SPUUpdater
	let termination = ApplicationTerminationCoordinator()
	var terminationCount = 0

	init() {
		_ = NSApplication.shared
		let logURL = FileManager.default.temporaryDirectory.appending(
			path: "AppDelegateQuitTests.\(UUID().uuidString).log")
		lifecycle = LauncherLifecycleStore(log: LauncherLog(fileURL: logURL))
		updater = LauncherUpdaterController(
			lifecycle: lifecycle, log: lifecycle.log, updateChannel: { .stable },
			// The unstamped test bundle resolves to a development build, which never updates.
			allowsAutomaticUpdates: true,
			activateApplication: {})
		sparkle = SPUUpdater(
			hostBundle: .main, applicationBundle: .main,
			userDriver: updater.userDriver, delegate: updater)
		termination.launcherUpdater = updater
		termination.blockingPresentationForQuit = { .update }
		termination.terminateApplication = { [weak self] in self?.terminationCount += 1 }
	}

	func prepareUpdateInstallation() {
		updater.userDriver.showReady(toInstallAndRelaunch: { _ in })
		updater.updater(sparkle, willInstallUpdate: .empty())
	}

	func sendQuitEvent(reason: AEKeyword? = nil) {
		let event = NSAppleEventDescriptor(
			eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEQuitApplication),
			targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
			transactionID: AETransactionID(kAnyTransactionID))
		if let reason {
			event.setAttribute(
				NSAppleEventDescriptor(enumCode: OSType(reason)),
				forKeyword: AEKeyword(kAEQuitReason))
		}
		termination.perform(
			NSSelectorFromString("handleQuitEvent:withReplyEvent:"),
			with: event, with: NSAppleEventDescriptor())
	}
}
