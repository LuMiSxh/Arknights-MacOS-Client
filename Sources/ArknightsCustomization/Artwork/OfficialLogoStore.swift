// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import CoreGraphics
import Observation

/// Owns the logo of the selected server and keeps trying to load it.
///
/// The logo needs nothing from the launcher API, so it never waits for the branding or the artwork.
@MainActor
@Observable
package final class OfficialLogoStore {
	package enum State {
		/// The first attempt runs, and nothing is wrong yet.
		case loading
		case available(CGImage)
		/// An attempt failed or takes too long. Later attempts can still deliver the logo.
		case failed
	}

	typealias Loader = @Sendable (GameRegion) async throws -> CGImage

	private var region: GameRegion?
	private var state: State = .loading

	private let loader: Loader
	private let clock: any Clock<Duration>
	private let log: LauncherLog
	@ObservationIgnored private let slot = TaskSlot()
	@ObservationIgnored private var isTrying = false

	init(loader: @escaping Loader, clock: any Clock<Duration> = ContinuousClock(), log: LauncherLog)
	{
		self.loader = loader
		self.clock = clock
		self.log = log
	}

	/// `loading` for every server that is not the last one asked for, so the state of one server
	/// never shows for another.
	package func state(for region: GameRegion) -> State {
		self.region == region ? state : .loading
	}

	/// Loads the logo of `region`. Does nothing when that logo is here or on its way, so every
	/// refresh can call it to start over after the last attempt failed.
	@discardableResult
	package func load(for region: GameRegion) -> Task<Void, Never>? {
		if self.region != region {
			self.region = region
			state = .loading
		} else if isTrying {
			return nil
		} else if case .available = state {
			return nil
		}
		isTrying = true
		return slot.replace { [weak self] token in await self?.keepTrying(region, token: token) }
	}

	private func keepTrying(_ region: GameRegion, token: TaskSlot.Token) async {
		let deadline = Task { await failAfterDeadline(token) }
		defer { deadline.cancel() }
		var retries = 0
		while true {
			do {
				let logo = try await loader(region)
				guard slot.owns(token) else { return }
				state = .available(logo)
				isTrying = false
				return
			} catch {
				guard slot.owns(token) else { return }
				state = .failed
				log.warning(
					.customization, "logo-load-failed", ["server": region.rawValue], error: error)
			}
			guard retries < AppConstants.Artwork.transientRetryLimit else { break }
			retries += 1
			let delay = ArtworkCache.retryDelay(retries)
			do {
				try await clock.sleep(for: delay, tolerance: delay / 10)
			} catch {
				return
			}
			guard slot.owns(token) else { return }
		}
		isTrying = false
	}

	/// The slow attempt keeps running: it can still deliver the logo.
	private func failAfterDeadline(_ token: TaskSlot.Token) async {
		do {
			try await clock.sleep(for: AppConstants.Artwork.logoLoadTimeout, tolerance: nil)
		} catch {
			return
		}
		guard slot.owns(token), case .loading = state else { return }
		state = .failed
	}
}

extension OfficialLogoStore.State: Equatable {
	package static func == (left: Self, right: Self) -> Bool {
		switch (left, right) {
		case (.loading, .loading), (.failed, .failed): true
		case (.available(let left), .available(let right)): left === right
		default: false
		}
	}
}
