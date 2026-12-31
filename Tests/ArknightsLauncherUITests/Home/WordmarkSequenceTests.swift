// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsTestSupport
import CoreGraphics
import Testing

@testable import ArknightsLauncherUI

struct WordmarkSequenceTests {
	private typealias Sequence = WordmarkSequence<String, String>

	@Test
	func aSwitchMorphsOnceAndTheFirstLogoOnlyFadesIn() {
		var sequence = Sequence()
		#expect(sequence.step(to: .logo("A"), server: "global", from: nil) == .fade)
		#expect(sequence.step(to: .logo("B"), server: "japan", from: "A") == .morph)
		#expect(sequence.step(to: .logo("B2"), server: "japan", from: "B") == .fade)
	}

	@Test
	func serversWithTheSameLogoDoNotMorph() {
		var sequence = Sequence()
		_ = sequence.step(to: .logo("CN"), server: "china", from: nil)
		#expect(sequence.step(to: .logo("CN"), server: "bilibili", from: "CN") == .none)
	}

	@Test
	func aLogoThatNeverReachedTheScreenIsStillOwed() {
		var sequence = Sequence()
		_ = sequence.step(to: .logo("A"), server: "global", from: nil)
		_ = sequence.step(to: .logo("CN"), server: "china", from: "A")
		// The next switch arrived before the first frame, so the old logo is still on screen.
		#expect(sequence.step(to: .logo("CN"), server: "bilibili", from: "A") == .morph)
	}

	@Test
	func anUncachedLogoEmptiesThePlaceAndThenFadesIn() {
		var sequence = Sequence()
		#expect(sequence.step(to: .empty, server: "global", from: nil) == .none)
		_ = sequence.step(to: .logo("A"), server: "global", from: nil)
		#expect(sequence.step(to: .empty, server: "korea", from: "A") == .fade)
		#expect(sequence.step(to: .logo("K"), server: "korea", from: nil) == .fade)
	}

	@Test
	func aLogoThatArrivesAfterTheNameMorphsOnce() {
		var sequence = Sequence()
		_ = sequence.step(to: .logo("A"), server: "global", from: nil)
		_ = sequence.step(to: .empty, server: "korea", from: "A")
		#expect(sequence.step(to: .text("KOREA"), server: "korea", from: nil) == .fade)
		#expect(sequence.step(to: .logo("K"), server: "korea", from: "KOREA") == .morph)
		#expect(sequence.step(to: .logo("K"), server: "korea", from: "K") == .none)
	}

	@Test
	@MainActor
	func thePreviousLogoLeavesOneSecondAfterASwitchToAnUncachedServer() async throws {
		let clock = RecordingClock()
		let view = WordmarkLayerView(clock: clock)
		let empty = view.held
		let context = try #require(
			CGContext(
				data: nil, width: 40, height: 10, bitsPerComponent: 8, bytesPerRow: 0,
				space: CGColorSpaceCreateDeviceRGB(),
				bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
		context.fill(CGRect(x: 0, y: 0, width: 40, height: 10))
		let logo = try #require(context.makeImage())
		await view.show(
			.init(region: .global, logo: .available(logo), text: "GLOBAL", ink: .white),
			reduceMotion: false)?.value
		#expect(view.held != empty)
		#expect(clock.sleeps.isEmpty)

		await view.show(
			.init(region: .korea, logo: .loading, text: "KOREA", ink: .white),
			reduceMotion: false)?.value
		#expect(view.held == empty)
		#expect(clock.sleeps.map(\.duration) == [.seconds(1)])
	}
}
