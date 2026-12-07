// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsGameRuntime
@testable import ArknightsLauncherUI

@MainActor
struct GameLaunchOwnershipTests {
	@Test
	func secondPlayClickDuringPreflightStartsOnlyOneLaunch() async throws {
		let api = BlockingBrandingAPI()
		let model = makeModel(api: api, installer: ControllableInstaller())
		await api.waitForBrandingRequest()

		model.arknights.gameSession.launch()
		let pendingID = try #require(model.arknights.gameSession.pendingLaunchID)
		model.arknights.gameSession.launch()
		model.arknights.gameSession.launch()

		#expect(model.arknights.gameSession.pendingLaunchID == pendingID)
		// The game is not installed, so the one launch ends with a single failure for its ID.
		await waitForCondition { model.lifecycle.state.presentation.failure?.id == pendingID }
		#expect(model.arknights.gameSession.session == nil)
		#expect(model.lifecycle.activity == .idle)

		// A session that already owns the launcher ignores further launches.
		let owned = LauncherActivity.runningGame(sessionID: UUID(), processIdentifier: 7)
		model.beginTestGameSession(owned)
		model.arknights.gameSession.launch()
		#expect(model.arknights.gameSession.pendingLaunchID == nil)
		#expect(model.lifecycle.activity == owned)
		await api.resolveBranding()
	}

	@Test
	func idleIsPublishedOnlyAfterWaitUntilStoppedReturns() async {
		let api = BlockingBrandingAPI()
		let model = makeModel(api: api, installer: ControllableInstaller())
		await api.waitForBrandingRequest()
		let sessionID = UUID()
		let activity = LauncherActivity.runningGame(sessionID: sessionID, processIdentifier: 42)
		model.beginTestGameSession(activity)
		let runtime = ControlledLaunchRuntime(blocksWait: true)

		model.arknights.gameSession.monitorGamePrefix(using: runtime, sessionID: sessionID)
		let monitor = model.arknights.gameSession.session?.monitorTask
		await runtime.waitStarted.wait()
		#expect(model.lifecycle.activity == activity)

		runtime.finishWait()
		await monitor?.value

		#expect(model.lifecycle.activity == .idle)
		#expect(model.arknights.gameSession.session == nil)
		await api.resolveBranding()
	}

	@Test
	func shieldedStopCompletesAfterTheOwningTaskIsCancelled() async {
		let api = BlockingBrandingAPI()
		let model = makeModel(api: api, installer: ControllableInstaller())
		await api.waitForBrandingRequest()
		let sessionID = UUID()
		model.beginTestGameSession(.runningGame(sessionID: sessionID, processIdentifier: 42))
		let runtime = ControlledLaunchRuntime()
		let owner = Task {
			await model.arknights.gameSession.stopAndFinishGameSession(
				using: runtime, sessionID: sessionID, processIdentifier: 42, region: .global)
		}
		await runtime.stopStarted.wait()

		owner.cancel()
		// The prefix is still owned while the cancelled owner waits for the shielded stop.
		#expect(!model.lifecycle.canBeginExclusiveActivity)
		runtime.finishStop()
		await owner.value

		#expect(!runtime.stopSawCancellation)
		#expect(runtime.stopCalls == 1)
		#expect(model.lifecycle.activity == .idle)
		await api.resolveBranding()
	}
}
