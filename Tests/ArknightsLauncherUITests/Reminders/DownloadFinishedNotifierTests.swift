// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import ArknightsTestSupport
import Foundation
import Synchronization
import Testing

@testable import ArknightsLauncherUI

private final class RecordingScheduler: NotificationScheduling {
	private struct State {
		var authorization: NotificationAuthorization
		var grantsRequest: Bool
		var requestCount = 0
		var added: [LocalNotification] = []
	}

	private let state: Mutex<State>

	init(authorization: NotificationAuthorization, grantsRequest: Bool = true) {
		state = Mutex(State(authorization: authorization, grantsRequest: grantsRequest))
	}

	var added: [LocalNotification] { state.withLock { $0.added } }
	var requestCount: Int { state.withLock { $0.requestCount } }

	func authorization() async -> NotificationAuthorization { state.withLock { $0.authorization } }

	func requestAuthorization() async throws -> Bool {
		state.withLock {
			$0.requestCount += 1
			$0.authorization = $0.grantsRequest ? .authorized : .denied
			return $0.grantsRequest
		}
	}

	func pendingIdentifiers() async -> Set<String> { [] }
	func add(_ notification: LocalNotification) async throws {
		state.withLock { $0.added.append(notification) }
	}
	func removePending(identifiers: Set<String>) {}
}

@MainActor
private struct Harness {
	let scheduler: RecordingScheduler
	let settings: LauncherPreferencesController
	let notifier: DownloadFinishedNotifier
	let suiteName = "DownloadFinishedNotifierTests.\(UUID().uuidString)"

	init(authorization: NotificationAuthorization, grantsRequest: Bool = true, isFrontmost: Bool) {
		scheduler = RecordingScheduler(authorization: authorization, grantsRequest: grantsRequest)
		let defaults = UserDefaults(suiteName: suiteName)!
		settings = LauncherPreferencesController(
			store: LauncherPreferencesStore(
				defaults: defaults, themeCacheURL: makeUnusedThemeCacheURL()))
		notifier = DownloadFinishedNotifier(
			scheduler: scheduler, settings: settings, isLauncherFrontmost: { isFrontmost })
	}

	func cleanUp() {
		UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
	}
}

@MainActor
struct DownloadFinishedNotifierTests {
	@Test
	func staysSilentUntilTheUserOptsIn() async {
		let harness = Harness(authorization: .authorized, isFrontmost: false)
		defer { harness.cleanUp() }

		await harness.notifier.downloadDidFinish(region: .global)

		#expect(harness.scheduler.added.isEmpty)
		#expect(harness.scheduler.requestCount == 0)
	}

	@Test
	func postsOnlyWhileTheLauncherIsInTheBackground() async {
		let background = Harness(authorization: .authorized, isFrontmost: false)
		let foreground = Harness(authorization: .authorized, isFrontmost: true)
		defer {
			background.cleanUp()
			foreground.cleanUp()
		}
		background.settings.notifiesWhenDownloadFinishes = true
		foreground.settings.notifiesWhenDownloadFinishes = true

		await background.notifier.downloadDidFinish(region: .japan)
		await foreground.notifier.downloadDidFinish(region: .japan)

		#expect(background.scheduler.added.map(\.identifier) == ["download.finished.japan"])
		#expect(foreground.scheduler.added.isEmpty)
	}

	@Test
	func turningItOnAsksForPermissionAndARefusalTurnsItBackOff() async {
		let harness = Harness(
			authorization: .notDetermined, grantsRequest: false, isFrontmost: false)
		defer { harness.cleanUp() }

		harness.settings.notifiesWhenDownloadFinishes = true
		await harness.notifier.preferenceDidChange()

		#expect(harness.scheduler.requestCount == 1)
		#expect(harness.settings.notifiesWhenDownloadFinishes == false)
		#expect(harness.notifier.isAccessDenied)
	}
}
