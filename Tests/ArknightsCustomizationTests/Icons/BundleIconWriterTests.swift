// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsTestSupport
import Dispatch
import Foundation
import Synchronization
import Testing

@testable import ArknightsCustomization

@MainActor
struct BundleIconWriterTests {
	/// Blocks the first write until `release` runs, and records the width of every written icon.
	private final class SlowBundle: Sendable {
		let started = Signal()
		private let released = DispatchSemaphore(value: 0)
		private let widths = Mutex<[CGFloat?]>([])

		var written: [CGFloat?] { widths.withLock { $0 } }

		func setIcon(_ image: NSImage?) -> Bool {
			started.fire()
			if written.isEmpty { released.wait() }
			widths.withLock { $0.append(image?.size.width) }
			return true
		}

		func release() { released.signal() }
	}

	private func icon(_ width: CGFloat) -> NSImage {
		NSImage(size: NSSize(width: width, height: width))
	}

	@Test
	func aNewerRequestReplacesTheOnesThatWait() async {
		let bundle = SlowBundle()
		let writer = BundleIconWriter(setIcon: bundle.setIcon)
		let first = Task { await writer.write(icon(1)) }
		await bundle.started.wait()
		let second = Task { await writer.write(icon(2)) }
		let third = Task { await writer.write(icon(3)) }
		// The main actor runs tasks in order, so both requests are queued after this one.
		await Task {}.value

		bundle.release()
		#expect(await first.value == .written)
		#expect(await second.value == .superseded)
		#expect(await third.value == .written)
		#expect(bundle.written == [1, 3])
	}

	@Test
	func quittingWaitsForTheWriteThatRuns() async {
		let bundle = SlowBundle()
		let writer = BundleIconWriter(setIcon: bundle.setIcon)
		let running = Task { await writer.write(icon(1)) }
		await bundle.started.wait()

		let quitting = Signal()
		let writtenAtQuit = Task { @concurrent in
			quitting.fire()
			writer.finish()
			return bundle.written
		}
		await quitting.wait()
		bundle.release()
		#expect(await writtenAtQuit.value == [1])
		#expect(await running.value == .written)
	}

	@Test
	func aResetRemovesTheIconAfterTheWriteThatRuns() async {
		let bundle = SlowBundle()
		let writer = BundleIconWriter(setIcon: bundle.setIcon)
		let running = Task { await writer.write(icon(1)) }
		await bundle.started.wait()
		bundle.release()
		#expect(writer.removeNow())
		#expect(bundle.written == [1, nil])
		#expect(await running.value == .written)
	}
}
