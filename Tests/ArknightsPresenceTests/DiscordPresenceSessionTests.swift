// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import ArknightsTestSupport
import Foundation
import Synchronization
import Testing

@testable import ArknightsPresence

struct DiscordPresenceSessionTests {
	@Test
	func staleSessionDoesNotClearNewerPresence() async throws {
		let directory = try TemporaryDirectory("DiscordPresenceSessionTests")
		defer { directory.remove() }
		let log = LauncherLog(fileURL: directory.url.appending(path: "launcher.log"))

		let connecting = Signal()
		let release = Signal()
		let first = FakeTransport(connectStarted: connecting, connectRelease: release)
		let second = FakeTransport()
		let transports = [first, second]
		let nextTransport = Mutex(0)

		let session = DiscordPresenceSession(
			clientID: "1539589207381770261",
			processIdentifier: 42,
			log: log,
			clock: ImmediateClock(),
			makeTransport: {
				let index = nextTransport.withLock { index in
					defer { index += 1 }
					return min(index, transports.count - 1)
				}
				return transports[index]
			}
		)

		let firstSession = UUID()
		let secondSession = UUID()
		let firstRequest = DiscordPresenceRequest(
			sessionID: firstSession,
			regionName: "Global",
			startedAt: Date(timeIntervalSince1970: 1_000)
		)
		let secondRequest = DiscordPresenceRequest(
			sessionID: secondSession,
			regionName: "Japan",
			startedAt: Date(timeIntervalSince1970: 2_000)
		)

		let firstApply = Task { await session.apply(.playing(firstRequest)) }
		await connecting.wait()
		let secondApply = Task { await session.apply(.playing(secondRequest)) }
		await second.activityRecorded.wait()
		release.fire()
		await firstApply.value
		await secondApply.value

		let state = await session.state
		let secondActivities = await second.activities
		let firstDisconnects = await first.disconnectCount
		let firstActivities = await first.activities
		#expect(state == .active(sessionID: secondSession))
		#expect(secondActivities.count == 1)
		#expect(secondActivities.last?.activity?.details == "Playing Arknights")
		#expect(secondActivities.last?.activity?.state == "Japan")
		#expect(secondActivities.last?.activity?.timestamps?.start == 2_000_000)
		#expect(firstDisconnects == 1)
		#expect(firstActivities.isEmpty)

		await session.apply(.idle)
		let finalState = await session.state
		let clearedActivities = await second.activities
		#expect(finalState == .idle)
		#expect(clearedActivities.last?.activity == nil)
	}

	@Test
	func staleClearDoesNotOverrideNewerPresence() async throws {
		let directory = try TemporaryDirectory("DiscordPresenceSessionTests")
		defer { directory.remove() }
		let log = LauncherLog(fileURL: directory.url.appending(path: "launcher.log"))

		let disconnectStarted = Signal()
		let disconnectRelease = Signal()
		let first = FakeTransport(
			disconnectStarted: disconnectStarted,
			disconnectRelease: disconnectRelease
		)
		let second = FakeTransport()
		let transports = [first, second]
		let nextTransport = Mutex(0)

		let session = DiscordPresenceSession(
			clientID: "1539589207381770261",
			processIdentifier: 42,
			log: log,
			clock: ImmediateClock(),
			makeTransport: {
				let index = nextTransport.withLock { index in
					defer { index += 1 }
					return min(index, transports.count - 1)
				}
				return transports[index]
			}
		)

		let firstRequest = DiscordPresenceRequest(
			sessionID: UUID(),
			regionName: "Global",
			startedAt: Date(timeIntervalSince1970: 1_000)
		)
		let secondRequest = DiscordPresenceRequest(
			sessionID: UUID(),
			regionName: "Japan",
			startedAt: Date(timeIntervalSince1970: 2_000)
		)

		await session.apply(.playing(firstRequest))
		let clearing = Task { await session.apply(.idle) }
		await disconnectStarted.wait()
		await session.apply(.playing(secondRequest))
		disconnectRelease.fire()
		await clearing.value

		let state = await session.state
		#expect(state == .active(sessionID: secondRequest.sessionID))
	}

	@Test
	func droppedConnectionIsRetriedUntilDiscordReturns() async throws {
		let directory = try TemporaryDirectory("DiscordPresenceSessionTests")
		defer { directory.remove() }
		let log = LauncherLog(fileURL: directory.url.appending(path: "launcher.log"))

		let first = FakeTransport()
		let last = FakeTransport()
		let unreachable = (0..<4).map { _ in FakeTransport(failure: .connect) }
		let rejecting = FakeTransport(failure: .activity)
		let transports = [first] + unreachable + [rejecting, last]
		let made = Mutex(0)
		let clock = RecordingClock()

		let session = DiscordPresenceSession(
			clientID: "1539589207381770261",
			processIdentifier: 42,
			log: log,
			clock: clock,
			makeTransport: {
				let index = made.withLock { index in
					defer { index += 1 }
					return min(index, transports.count - 1)
				}
				return transports[index]
			}
		)
		let request = DiscordPresenceRequest(
			sessionID: UUID(),
			regionName: "Global",
			startedAt: Date(timeIntervalSince1970: 1_000)
		)

		await session.apply(.playing(request))
		await first.monitoring.wait()
		await first.close()
		try #require(await last.monitoring.wait(timeout: .seconds(5)))

		let state = await session.state
		let activities = await last.activities
		#expect(state == .active(sessionID: request.sessionID))
		#expect(activities.map(\.activity?.state) == ["Global"])
		#expect(await rejecting.disconnectCount == 1)
		#expect(made.withLock { $0 } == 7)
		#expect(clock.sleeps.map(\.duration) == [1, 2, 4, 8, 10, 10].map { .seconds($0) })
		#expect(
			clock.sleeps.map(\.tolerance)
				== [100, 200, 400, 800, 1_000, 1_000].map { .milliseconds($0) })
		await session.apply(.idle)
	}

	@Test
	func idleEndsTheWaitForTheNextAttempt() async throws {
		let directory = try TemporaryDirectory("DiscordPresenceSessionTests")
		defer { directory.remove() }
		let log = LauncherLog(fileURL: directory.url.appending(path: "launcher.log"))

		let first = FakeTransport()
		let made = Mutex(0)
		let clock = WatchedClock()

		let session = DiscordPresenceSession(
			clientID: "1539589207381770261",
			processIdentifier: 42,
			log: log,
			clock: clock,
			makeTransport: {
				made.withLock { $0 += 1 }
				return first
			}
		)

		await session.apply(
			.playing(
				DiscordPresenceRequest(
					sessionID: UUID(),
					regionName: "Global",
					startedAt: Date(timeIntervalSince1970: 1_000)
				)))
		await first.monitoring.wait()
		await first.close()
		try #require(await clock.sleeping.wait(timeout: .seconds(5)))

		await session.apply(.idle)

		#expect(await clock.cancelled.wait(timeout: .seconds(5)))
		#expect(await session.state == .idle)
		#expect(made.withLock { $0 } == 1)
	}
}

/// A clock whose sleeps end only on cancellation, and that reports when one starts and ends.
private struct WatchedClock: Clock {
	typealias Instant = TestClockInstant

	let sleeping = Signal()
	let cancelled = Signal()

	var now: Instant { ParkedClock().now }
	var minimumResolution: Duration { ParkedClock().minimumResolution }

	func sleep(until deadline: Instant, tolerance: Duration?) async throws {
		sleeping.fire()
		do {
			try await ParkedClock().sleep(until: deadline, tolerance: tolerance)
		} catch {
			cancelled.fire()
			throw error
		}
	}
}

private struct ImmediateClock: Clock {
	typealias Duration = Swift.Duration
	typealias Instant = ContinuousClock.Instant

	var now: Instant { ContinuousClock().now }
	var minimumResolution: Duration { .zero }

	func sleep(until deadline: Instant, tolerance: Duration?) async throws {}
}

private actor FakeTransport: DiscordIPCTransport {
	/// The step that throws.
	enum Failure {
		case connect
		case activity
	}

	struct Call: Sendable {
		let activity: DiscordIPCActivity?
		let pid: Int32
	}

	private(set) var activities: [Call] = []
	private(set) var disconnectCount = 0
	let activityRecorded = Signal()

	private let connectStarted: Signal?
	private let connectRelease: Signal?
	private let disconnectStarted: Signal?
	private let disconnectRelease: Signal?
	private let closed = Signal()
	private let failure: Failure?
	let monitoring = Signal()

	init(
		failure: Failure? = nil,
		connectStarted: Signal? = nil,
		connectRelease: Signal? = nil,
		disconnectStarted: Signal? = nil,
		disconnectRelease: Signal? = nil
	) {
		self.failure = failure
		self.connectStarted = connectStarted
		self.connectRelease = connectRelease
		self.disconnectStarted = disconnectStarted
		self.disconnectRelease = disconnectRelease
	}

	func connect(clientID: String) async throws {
		connectStarted?.fire()
		await connectRelease?.wait()
		if failure == .connect { throw CocoaError(.fileNoSuchFile) }
	}

	/// Discord closes the socket.
	func close() {
		closed.fire()
	}

	func setActivity(_ activity: DiscordIPCActivity?, pid: Int32) async throws {
		if failure == .activity { throw CocoaError(.fileWriteUnknown) }
		activities.append(Call(activity: activity, pid: pid))
		activityRecorded.fire()
	}

	func waitForDisconnect() async {
		monitoring.fire()
		await closed.wait()
	}

	func disconnect() async {
		disconnectCount += 1
		closed.fire()
		disconnectStarted?.fire()
		await disconnectRelease?.wait()
	}
}
