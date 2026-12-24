// SPDX-License-Identifier: MPL-2.0

import Synchronization

/// A clock that returns from every sleep at once and records what was requested.
/// A non-zero `step` also moves time forward on every read, so interval gates always admit.
package final class RecordingClock: Clock, @unchecked Sendable {
	package typealias Instant = TestClockInstant

	package struct Sleep: Equatable, Sendable {
		package let duration: Duration
		package let tolerance: Duration?
	}

	private struct State {
		var elapsed = Duration.zero
		var recorded: [Sleep] = []
	}

	private let state = Mutex(State())

	private let step: Duration

	package init(step: Duration = .zero) {
		self.step = step
	}

	package var now: Instant {
		Instant(
			offset: state.withLock { state in
				state.elapsed += step
				return state.elapsed
			})
	}
	package var minimumResolution: Duration { .nanoseconds(1) }
	package var sleeps: [Sleep] { state.withLock { $0.recorded } }

	package func sleep(until deadline: Instant, tolerance: Duration?) async throws {
		try Task.checkCancellation()
		state.withLock { state in
			state.recorded.append(
				Sleep(duration: state.elapsed.distance(to: deadline.offset), tolerance: tolerance))
			state.elapsed = max(state.elapsed, deadline.offset)
		}
	}
}

extension Duration {
	fileprivate func distance(to other: Duration) -> Duration { other - self }
}
