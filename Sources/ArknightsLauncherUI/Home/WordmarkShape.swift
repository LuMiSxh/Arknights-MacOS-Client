// SPDX-License-Identifier: MPL-2.0

import Accelerate
import CoreGraphics

/// The outline of a wordmark: how much ink covers each pixel, with row 0 at the top.
///
/// Server logos have a single colour, so the outline is all that a morph needs. The view adds the ink.
nonisolated struct WordmarkShape: Equatable, Sendable {
	let width: Int
	let height: Int
	private(set) var coverage: [UInt8]

	/// The empty shape, which a wordmark fades in from.
	init(width: Int, height: Int) {
		self.width = width
		self.height = height
		coverage = [UInt8](repeating: 0, count: width * height)
	}

	/// Fits `logo` into the canvas, on the leading edge and centered vertically.
	init(_ logo: CGImage, width: Int, height: Int) {
		self.init(width: width, height: height)
		let scale = min(
			CGFloat(width) / CGFloat(logo.width), CGFloat(height) / CGFloat(logo.height))
		let size = CGSize(
			width: CGFloat(logo.width) * scale, height: CGFloat(logo.height) * scale)
		coverage.withUnsafeMutableBytes { bytes in
			let context = CGContext(
				data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
				bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
				bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue)
			context?.interpolationQuality = .high
			context?.draw(
				logo,
				in: CGRect(
					origin: CGPoint(x: 0, y: (CGFloat(height) - size.height) / 2), size: size))
		}
	}

	/// The shape in the alpha channel of a black image, for a mask layer. Core Animation ignores
	/// images that have only an alpha channel.
	var mask: CGImage? {
		let pixels = coverage.map { UInt32($0) << 24 }
		return pixels.withUnsafeBytes { CGDataProvider(data: Data($0) as CFData) }.flatMap {
			CGImage(
				width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
				bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
				bitmapInfo: CGBitmapInfo(
					rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue
						| CGBitmapInfo.byteOrder32Little.rawValue),
				provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
		}
	}

	fileprivate func replacingCoverage(_ coverage: [UInt8]) -> WordmarkShape {
		var copy = self
		copy.coverage = coverage
		return copy
	}

	/// The columns that hold ink, or nil for an empty shape.
	fileprivate var inkedColumns: ClosedRange<Float>? {
		let inked = (0..<width).filter { column in
			stride(from: column, to: coverage.count, by: width).contains { coverage[$0] > 76 }
		}
		guard let first = inked.first, let last = inked.last else { return nil }
		return Float(first)...Float(last)
	}
}

/// The shapes between two wordmarks.
nonisolated enum WordmarkTransition {
	/// Radius of the blur in the middle of a morph, in pixels. Enough to join neighbouring
	/// strokes, little enough to keep the letters apart.
	private static let blurRadius: Float = 4
	/// Share of the strongest ink where the blurred mix is cut. Below a half, so thin strokes stay.
	private static let threshold: Float = 0.275

	/// Plain cross-fade. The first frame is one step away from `start`, and the last is `end`.
	@concurrent
	static func fade(
		from start: WordmarkShape, to end: WordmarkShape, count: Int
	) async -> [WordmarkShape] {
		crossfade(from: start, to: end, count: count)
	}

	/// Lets the ink flow from one wordmark into the other. The frames are as in `fade`.
	///
	/// Both shapes are stretched to a width between the two, so the letters travel instead of
	/// vanishing where the other wordmark has none. Then they are mixed, blurred, and cut at a
	/// threshold: strokes that are close join like drops and part again.
	@concurrent
	static func morph(
		from start: WordmarkShape, to end: WordmarkShape, count: Int
	) async -> [WordmarkShape] {
		guard let from = start.inkedColumns, let to = end.inkedColumns else {
			return crossfade(from: start, to: end, count: count)
		}
		let old = start.coverage.map { Float($0) / 255 }
		let new = end.coverage.map { Float($0) / 255 }
		return steps(count).map { progress in
			guard progress < 1 else { return end }
			let lower = from.lowerBound + (to.lowerBound - from.lowerBound) * progress
			let upper = from.upperBound + (to.upperBound - from.upperBound) * progress
			let leaving = stretched(old, columns: from, to: lower...upper, width: start.width)
			let arriving = stretched(new, columns: to, to: lower...upper, width: start.width)
			let strength = sin(.pi * progress)
			let ink = joined(
				vDSP.linearInterpolate(leaving, arriving, using: progress), width: start.width,
				strength: strength)
			// Small lettering is lost in the join, so the nearer wordmark brings it back at the
			// ends. The mix would show a ghost of the other one there.
			let nearer = progress < 0.5 ? leaving : arriving
			let share = max(1 - strength * 3, 0)
			return start.replacingCoverage(
				vDSP.linearInterpolate(ink, nearer, using: share).map {
					UInt8((min(max($0, 0), 1) * 255).rounded())
				})
		}
	}

	private static func crossfade(
		from start: WordmarkShape, to end: WordmarkShape, count: Int
	) -> [WordmarkShape] {
		steps(count).map { progress in
			start.replacingCoverage(
				zip(start.coverage, end.coverage).map { old, new in
					UInt8((Float(old) + (Float(new) - Float(old)) * progress).rounded())
				})
		}
	}

	private static func steps(_ count: Int) -> [Float] {
		(1...max(count, 1)).map { Float($0) / Float(max(count, 1)) }
	}

	/// Stretches `source` sideways so that one range of columns lands on the other.
	private static func stretched(
		_ source: [Float], columns: ClosedRange<Float>, to targetColumns: ClosedRange<Float>,
		width: Int
	) -> [Float] {
		let targetSpan = max(targetColumns.upperBound - targetColumns.lowerBound, 1)
		let scale = (columns.upperBound - columns.lowerBound) / targetSpan
		// Every row samples the same columns.
		let samples = (0..<width).compactMap {
			column -> (target: Int, source: Int, share: Float)? in
			let position = columns.lowerBound + (Float(column) - targetColumns.lowerBound) * scale
			guard position >= 0, position < Float(width - 1) else { return nil }
			return (column, Int(position), position - position.rounded(.down))
		}
		var target = [Float](repeating: 0, count: source.count)
		source.withUnsafeBufferPointer { source in
			target.withUnsafeMutableBufferPointer { target in
				for row in stride(from: 0, to: source.count, by: width) {
					for sample in samples {
						let left = source[row + sample.source]
						let right = source[row + sample.source + 1]
						target[row + sample.target] = left + (right - left) * sample.share
					}
				}
			}
		}
		return target
	}

	/// Blurs the mix and cuts it back to a crisp edge. `strength` is 0 at both ends of the morph.
	private static func joined(_ mix: [Float], width: Int, strength: Float) -> [Float] {
		let blurred = blur(mix, width: width, radius: blurRadius * strength)
		let edge = threshold * (blurred.max() ?? 0)
		let softness = 0.12 + 0.25 * (1 - strength)
		return blurred.map { value in
			let ramp = min(max((value - edge) / softness, 0), 1)
			return ramp * ramp * (3 - 2 * ramp)
		}
	}

	private static func blur(_ values: [Float], width: Int, radius: Float) -> [Float] {
		let reach = Int((radius * 3).rounded(.up))
		guard reach > 0 else { return values }
		let weights = (-reach...reach).map { exp(-Float($0 * $0) / (2 * radius * radius)) }
		let total = weights.reduce(0, +)
		let kernel = weights.map { $0 / total }
		var input = values
		var output = values
		let status = input.withUnsafeMutableBufferPointer { input in
			output.withUnsafeMutableBufferPointer { output in
				var from = plane(input, width: width)
				var to = plane(output, width: width)
				return vImageSepConvolve_PlanarF(
					&from, &to, nil, 0, 0, kernel, UInt32(kernel.count), kernel,
					UInt32(kernel.count), 0, 0, vImage_Flags(kvImageEdgeExtend))
			}
		}
		return status == kvImageNoError ? output : values
	}

	private static func plane(
		_ values: UnsafeMutableBufferPointer<Float>, width: Int
	) -> vImage_Buffer {
		vImage_Buffer(
			data: values.baseAddress, height: vImagePixelCount(values.count / width),
			width: vImagePixelCount(width), rowBytes: width * MemoryLayout<Float>.stride)
	}
}
