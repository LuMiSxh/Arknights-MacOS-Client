// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

/// The playtime bookkeeping a game session needs. The composition root injects the implementation.
@MainActor
package protocol PlaytimeRecording: AnyObject {
	func start(sessionID: UUID, region: GameRegion)
	@discardableResult
	func finish(sessionID: UUID) -> TimeInterval?
	/// Writes the final state synchronously because the process may exit before an asynchronous save.
	func persistForTermination()
}
