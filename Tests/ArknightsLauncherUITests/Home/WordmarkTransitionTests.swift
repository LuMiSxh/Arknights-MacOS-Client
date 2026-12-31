// SPDX-License-Identifier: MPL-2.0

import CoreGraphics
import Testing

@testable import ArknightsLauncherUI

struct WordmarkTransitionTests {
	private static let size = 40

	/// Ink in the given rows, counted from the top, over the full width.
	private func shape(rows: Range<Int>) throws -> WordmarkShape {
		let context = try #require(
			CGContext(
				data: nil, width: Self.size, height: Self.size, bitsPerComponent: 8, bytesPerRow: 0,
				space: CGColorSpaceCreateDeviceRGB(),
				bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
		context.fill(
			CGRect(x: 0, y: Self.size - rows.upperBound, width: Self.size, height: rows.count))
		return WordmarkShape(
			try #require(context.makeImage()), width: Self.size, height: Self.size)
	}

	private func ink(_ shape: WordmarkShape, row: Int) -> UInt8 {
		shape.coverage[row * Self.size + Self.size / 2]
	}

	@Test
	func aMorphEndsOnTheNewWordmarkWithoutAGhostOfTheOldOne() async throws {
		let old = try shape(rows: 2..<8)
		let new = try shape(rows: 30..<36)
		let frames = await WordmarkTransition.morph(from: old, to: new, count: 50)

		#expect(frames.count == 50)
		#expect(frames.last == new)
		// The old wordmark used to come back faintly in the last frames.
		#expect(frames[45...48].map { ink($0, row: 5) } == [0, 0, 0, 0])
		#expect(ink(frames[48], row: 33) == 255)
	}

	@Test
	func anEmptyPlaceFadesInsteadOfMorphing() async throws {
		let new = try shape(rows: 30..<36)
		let empty = WordmarkShape(width: Self.size, height: Self.size)
		let frames = await WordmarkTransition.morph(from: empty, to: new, count: 4)
		#expect(frames.map { ink($0, row: 33) } == [64, 128, 191, 255])
	}
}
