// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsTestSupport
import Foundation
import Synchronization
import Testing

@testable import ArknightsCustomization

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DynamicIconTests {
	private final class Bundle: Sendable {
		private let widths = Mutex<[CGFloat?]>([])
		private let accepts: Bool

		init(accepts: Bool = true) { self.accepts = accepts }

		var written: [CGFloat?] { widths.withLock { $0 } }
		func setIcon(_ image: NSImage?) -> Bool {
			widths.withLock { $0.append(image?.size.width) }
			return accepts
		}
	}

	private func icon(_ width: CGFloat) -> RenderedIcon {
		RenderedIcon(NSImage(size: NSSize(width: width, height: width)))
	}

	@Test
	func aLateIconOfAnOlderArtworkNeverReachesTheBundle() async throws {
		let renderer = ControlledRequestGate<RenderedIcon?, Double>()
		let bundle = Bundle()
		let fixture = try makeCustomizationController(
			usesDynamicTheme: true,
			// The older icon arrives although its request was cancelled.
			dynamicIconRenderer: { hue in
				await Task { try? await renderer.next(hue) }.value ?? nil
			},
			setBundleIcon: bundle.setIcon
		)
		defer { fixture.temporary.remove() }

		let older = fixture.controller.updateDynamicAppIcon(hue: 0.1)
		await renderer.waitForRequestCount(1)
		let newer = fixture.controller.updateDynamicAppIcon(hue: 0.7)
		await renderer.waitForRequestCount(2)
		await renderer.resolve(1, with: icon(70))
		await newer?.value
		await renderer.resolve(0, with: icon(10))
		await older?.value

		#expect(bundle.written == [70])
		#expect(fixture.preferences.lastAppliedDynamicIcon()?.hue == 0.7)
	}

	@Test
	func anIconThatTheBundleAlreadyHasIsNotWrittenAgain() async throws {
		let bundle = Bundle()
		let fixture = try makeCustomizationController(
			usesDynamicTheme: true,
			dynamicIconRenderer: { [icon = icon(70)] _ in icon },
			setBundleIcon: bundle.setIcon
		)
		defer { fixture.temporary.remove() }

		await fixture.controller.updateDynamicAppIcon(hue: 0.7)?.value
		await fixture.controller.updateDynamicAppIcon(hue: 0.7)?.value

		#expect(bundle.written == [70])
	}

	@Test
	func anIconThatFinderRejectedIsWrittenAgain() async throws {
		let bundle = Bundle(accepts: false)
		let fixture = try makeCustomizationController(
			usesDynamicTheme: true,
			dynamicIconRenderer: { [icon = icon(70)] _ in icon },
			setBundleIcon: bundle.setIcon
		)
		defer { fixture.temporary.remove() }

		await fixture.controller.updateDynamicAppIcon(hue: 0.7)?.value
		await fixture.controller.updateDynamicAppIcon(hue: 0.7)?.value
		await fixture.controller.updateDynamicAppIcon(hue: nil)?.value
		await fixture.controller.updateDynamicAppIcon(hue: nil)?.value

		#expect(bundle.written == [70, 70, nil, nil])
	}

	@Test
	func aThemeChangeDuringTheRestoreKeepsTheSavedCustomIcon() async throws {
		let bundle = Bundle()
		let saved = try #require(solidImage(.systemRed).tiffRepresentation)
		var controller: CustomizationController?
		var themeChange: Task<Void, Never>?
		let fixture = try makeCustomizationController(
			usesDynamicTheme: true,
			dataLoader: { _ in saved },
			dynamicIconRenderer: { [icon = icon(70)] _ in icon },
			setBundleIcon: bundle.setIcon,
			// The custom icon is in the Dock, and its bundle write has not started.
			setRunningIcon: { _ in
				guard let restoring = controller else { return }
				controller = nil
				themeChange = restoring.updateDynamicAppIcon(hue: 0.7)
			}
		)
		defer { fixture.temporary.remove() }
		controller = fixture.controller

		#expect(await fixture.controller.loadCustomAppIcon())
		await themeChange?.value
		#expect(bundle.written == [64])
	}
}
