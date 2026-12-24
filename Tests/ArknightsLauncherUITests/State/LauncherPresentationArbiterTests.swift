// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation
import Testing

@testable import ArknightsLauncherUI

@MainActor
@Test
func aSameFailureUpdateReplacesThePresentedValue() {
	var arbiter = LauncherPresentationArbiter()
	let id = UUID()
	let failure = LauncherFailurePresentation(
		id: id,
		message: "Waiting",
		code: nil,
		context: SupportContext(operation: .launcher, region: nil),
		actions: [.retry],
		blocksGameLaunch: true
	)
	let busy = LauncherFailurePresentation(
		id: id,
		message: "Retrying…",
		code: nil,
		context: failure.context,
		actions: failure.actions,
		blocksGameLaunch: true
	)

	arbiter.request(.failure(failure))
	arbiter.request(.failure(busy))

	#expect(arbiter.current == .failure(busy))
}

private let stopFailure = LauncherPresentationDestination.failure(
	LauncherFailurePresentation(
		id: UUID(), message: "Failed", code: nil,
		context: SupportContext(operation: .launcher, region: nil), actions: [.retry]))

@MainActor
@Test
func aFailureOverAnUpdateIsShownAndThenTheUpdateReturns() {
	var arbiter = LauncherPresentationArbiter()
	arbiter.request(.update)

	arbiter.request(stopFailure)
	#expect(arbiter.current == stopFailure)

	arbiter.dismissCurrent()
	arbiter.didDismiss()
	#expect(arbiter.current == .update)
}

@MainActor
@Test
func anUpdateRequestedBehindAFailureIsShownAfterIt() {
	var arbiter = LauncherPresentationArbiter()
	arbiter.request(stopFailure)

	arbiter.request(.update)
	#expect(arbiter.current == stopFailure)

	arbiter.dismissCurrent()
	arbiter.didDismiss()
	#expect(arbiter.current == .update)
}
