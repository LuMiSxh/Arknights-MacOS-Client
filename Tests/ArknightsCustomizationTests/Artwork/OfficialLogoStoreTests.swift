// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsTestSupport
import CoreGraphics
import Foundation
import Testing

@testable import ArknightsCustomization

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct OfficialLogoStoreTests {
	private typealias Gate = ControlledRequestGate<CGImage, GameRegion>

	private func makeStore(
		clock: any Clock<Duration>, loader: @escaping OfficialLogoStore.Loader
	) -> OfficialLogoStore {
		let log = FileManager.default.temporaryDirectory
			.appending(path: "OfficialLogoStoreTests.\(UUID().uuidString)/launcher.log")
		return OfficialLogoStore(loader: loader, clock: clock, log: LauncherLog(fileURL: log))
	}

	private func makeLogo() throws -> CGImage {
		let context = CGContext(
			data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
			space: CGColorSpaceCreateDeviceRGB(),
			bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
		return try #require(context?.makeImage())
	}

	@Test
	func aSwitchToAServerWithoutACachedLogoNeverReportsAFailure() async throws {
		let gate = Gate()
		let store = makeStore(clock: ParkedClock()) { try await gate.next($0) }
		let (global, korea) = (try makeLogo(), try makeLogo())
		store.load(for: .global)
		await gate.waitForRequestCount(1)
		await gate.resolve(0, with: global)
		await waitForCondition { store.state(for: .global) == .available(global) }

		// Between the server change and the request.
		#expect(store.state(for: .korea) == .loading)
		store.load(for: .korea)
		#expect(store.state(for: .korea) == .loading)
		await gate.waitForRequestCount(2)
		#expect(store.state(for: .korea) == .loading)

		await gate.resolve(1, with: korea)
		await waitForCondition { store.state(for: .korea) != .loading }
		#expect(store.state(for: .korea) == .available(korea))
	}

	@Test
	func aFailedRequestIsReportedAtOnce() async {
		let store = makeStore(clock: ParkedClock()) { _ in throw URLError(.notConnectedToInternet) }
		store.load(for: .korea)
		await waitForCondition { store.state(for: .korea) != .loading }
		#expect(store.state(for: .korea) == .failed)
	}

	@Test
	func aSlowRequestIsReportedAfterTheTimeoutAndCanStillDeliver() async throws {
		let gate = Gate()
		let clock = RecordingClock()
		let store = makeStore(clock: clock) { try await gate.next($0) }
		let logo = try makeLogo()
		store.load(for: .korea)
		await gate.waitForRequestCount(1)
		await waitForCondition { store.state(for: .korea) == .failed }
		#expect(clock.sleeps.map(\.duration) == [.seconds(5)])

		await gate.resolve(0, with: logo)
		await waitForCondition { store.state(for: .korea) == .available(logo) }
	}

	@Test
	func theFailureStaysDuringARetryUntilTheLogoArrives() async throws {
		let attempts = AttemptCounter()
		let (retrying, answer) = (Signal(), Signal())
		let logo = try makeLogo()
		let store = makeStore(clock: RecordingClock()) { _ in
			guard await attempts.next() > 1 else { throw URLError(.timedOut) }
			retrying.fire()
			await answer.wait()
			return logo
		}
		store.load(for: .korea)
		#expect(await retrying.wait(timeout: .seconds(10)))
		#expect(store.state(for: .korea) == .failed)

		answer.fire()
		await waitForCondition { store.state(for: .korea) == .available(logo) }
	}

	@Test
	func retriesAreBoundedAndARefreshStartsOver() async {
		let attempts = AttemptCounter()
		let store = makeStore(clock: RecordingClock()) { _ in
			_ = await attempts.next()
			throw URLError(.timedOut)
		}
		await store.load(for: .korea)?.value
		#expect(await attempts.count == 4)

		await store.load(for: .korea)?.value
		#expect(await attempts.count == 8)
		#expect(store.state(for: .korea) == .failed)
	}

	@Test
	func aSkippedServerShowsNeitherItsLogoNorItsFailure() async throws {
		let japan = Gate()
		let releases = [GameRegion.korea: Signal(), .taiwan: Signal()]
		let logo = try makeLogo()
		// Ignores cancellation, so the answers arrive after the switch.
		let store = makeStore(clock: ParkedClock()) { region in
			switch region {
			case .korea:
				await Task { await releases[region]?.wait() }.value
				return logo
			case .taiwan:
				await Task { await releases[region]?.wait() }.value
				throw URLError(.timedOut)
			default: return try await japan.next(region)
			}
		}
		let first = store.load(for: .korea)
		let second = store.load(for: .taiwan)
		store.load(for: .japan)
		await japan.waitForRequestCount(1)

		for release in releases.values { release.fire() }
		await first?.value
		await second?.value
		#expect(store.state(for: .japan) == .loading)
		#expect(store.state(for: .korea) == .loading)
		#expect(store.state(for: .taiwan) == .loading)
	}
}

private actor AttemptCounter {
	private(set) var count = 0

	func next() -> Int {
		count += 1
		return count
	}
}
