// SPDX-License-Identifier: MPL-2.0

import ArknightsCore

/// Orders Game Mode requests: each one awaits the previous one, so `off` never overtakes `on`.
@MainActor
final class GameModeChain {
	private var tail: Task<Void, Never>?

	/// An `on` request is dropped when `isWanted` is false by the time it reaches the front.
	func request(on: Bool, log: LauncherLog, isWanted: @escaping @MainActor () -> Bool) {
		let previous = tail
		tail = Task { [log] in
			await previous?.value
			if on, !isWanted() { return }
			await GamePolicyControl.setGameMode(on: on, log: log)
		}
	}
}
