// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsLauncherUI
import Observation

/// Mirrors the game download percent onto the Dock tile badge. The label changes at most once
/// per whole percent, so the tile redraws far less than the progress updates.
@MainActor
final class DockProgressBadge {
	private let model: LauncherViewModel
	private let setLabel: (String?) -> Void
	private var observationTask: Task<Void, Never>?
	private var shownPercent: Int?

	init(model: LauncherViewModel, setLabel: @escaping (String?) -> Void) {
		self.model = model
		self.setLabel = setLabel
		observationTask = Task { [weak self] in
			// Observation tracking fires once, so the loop re-arms it after every change.
			// `self` stays weak across the await, so releasing the badge ends the loop via deinit.
			while !Task.isCancelled {
				guard let changes = self?.showAndTrackNextChange() else { return }
				var iterator = changes.makeAsyncIterator()
				guard await iterator.next() != nil else { return }
			}
		}
	}

	private func showAndTrackNextChange() -> AsyncStream<Void> {
		let (changes, continuation) = AsyncStream<Void>.makeStream(
			bufferingPolicy: .bufferingNewest(1))
		let percent = withObservationTracking {
			model.downloadPercent
		} onChange: {
			continuation.yield(())
		}
		show(percent)
		return changes
	}

	isolated deinit {
		observationTask?.cancel()
	}

	private func show(_ percent: Int?) {
		guard percent != shownPercent else { return }
		shownPercent = percent
		setLabel(percent.map { "\($0)%" })
	}
}
