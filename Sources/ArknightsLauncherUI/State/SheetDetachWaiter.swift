// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore

/// Runs an action once no window has an attached sheet, which AppKit requires before it quits.
@MainActor
package final class SheetDetachWaiter {
	private var observer: Any?
	private var timeoutTask: Task<Void, Never>?
	private var action: (() -> Void)?

	package init() {}

	/// Runs `action` at once without an attached sheet, else when the last sheet ends or after a
	/// bounded wait. Does nothing while an earlier action still waits.
	package func run(_ action: @escaping () -> Void) {
		guard hasAttachedSheet else {
			action()
			return
		}
		// SwiftUI clears presentation state before AppKit detaches the sheet, so wait for
		// the sheet-end event. The one-shot timeout covers the event never arriving.
		guard self.action == nil else { return }
		self.action = action
		observer = NotificationCenter.default.addObserver(
			forName: NSWindow.didEndSheetNotification, object: nil, queue: .main
		) { [weak self] _ in
			MainActor.assumeIsolated {
				self?.sheetDidEnd()
			}
		}
		timeoutTask = Task { [weak self] in
			do {
				try await Task.sleep(for: AppConstants.Timeouts.quitSheetDetachTimeout)
			} catch {
				return
			}
			// The bounded fallback proceeds even when a sheet is still attached.
			self?.finish()
		}
	}

	private var hasAttachedSheet: Bool {
		NSApp?.windows.contains(where: { $0.attachedSheet != nil }) == true
	}

	private func sheetDidEnd() {
		guard !hasAttachedSheet else { return }
		finish()
	}

	// The action doubles as the arming token: the first path to reach this takes it,
	// so the other path can no longer run it twice.
	private func finish() {
		guard let action else { return }
		self.action = nil
		if let observer { NotificationCenter.default.removeObserver(observer) }
		observer = nil
		timeoutTask?.cancel()
		timeoutTask = nil
		action()
	}
}
