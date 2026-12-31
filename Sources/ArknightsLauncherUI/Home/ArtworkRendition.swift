// SPDX-License-Identifier: MPL-2.0

import Accelerate
import CoreGraphics

/// An artwork prepared for display off the main actor, so Core Animation has nothing left to scale
/// or convert when the layer first appears.
nonisolated struct ArtworkRendition: Sendable {
	let sharp: CGImage
	/// A small blurred copy that stands for the picture while it melts.
	let soft: CGImage

	/// Long edge of the blurred copy in pixels. The layer scales it up to the window.
	private static let softEdge = 128
	/// Tent kernel of the blur, in pixels of the blurred copy.
	private static let softKernel: UInt32 = 9

	/// `pixels` is the largest area the artwork can cover. Smaller artwork is never scaled up.
	@concurrent
	static func render(
		_ source: CGImage, covering pixels: CGSize, colorSpace: CGColorSpace
	) async -> ArtworkRendition? {
		let scale = min(
			1,
			max(pixels.width / CGFloat(source.width), pixels.height / CGFloat(source.height)))
		guard let sharp = draw(source, scale: scale, colorSpace: colorSpace),
			let soft = blur(sharp, colorSpace: colorSpace)
		else { return nil }
		return ArtworkRendition(sharp: sharp, soft: soft)
	}

	/// The blurred copy alone, for a picture that is already on screen.
	@concurrent
	static func soften(_ source: CGImage, colorSpace: CGColorSpace) async -> CGImage? {
		blur(source, colorSpace: colorSpace)
	}

	private static func blur(_ source: CGImage, colorSpace: CGColorSpace) -> CGImage? {
		let scale = min(1, CGFloat(softEdge) / CGFloat(max(source.width, source.height)))
		guard let small = context(for: source, scale: scale, colorSpace: colorSpace),
			let blurred = context(for: source, scale: scale, colorSpace: colorSpace),
			let input = small.data, let output = blurred.data
		else { return nil }
		small.draw(source, in: CGRect(x: 0, y: 0, width: small.width, height: small.height))
		var from = vImage_Buffer(
			data: input, height: vImagePixelCount(small.height),
			width: vImagePixelCount(small.width), rowBytes: small.bytesPerRow)
		var to = vImage_Buffer(
			data: output, height: from.height, width: from.width, rowBytes: blurred.bytesPerRow)
		let status = vImageTentConvolve_ARGB8888(
			&from, &to, nil, 0, 0, softKernel, softKernel, nil, vImage_Flags(kvImageEdgeExtend))
		guard status == kvImageNoError else { return nil }
		return blurred.makeImage()
	}

	private static func draw(
		_ source: CGImage, scale: CGFloat, colorSpace: CGColorSpace
	) -> CGImage? {
		guard let context = context(for: source, scale: scale, colorSpace: colorSpace)
		else { return nil }
		context.draw(
			source, in: CGRect(x: 0, y: 0, width: context.width, height: context.height))
		return context.makeImage()
	}

	/// An opaque context in the pixel format that Core Animation shows without a conversion.
	private static func context(
		for source: CGImage, scale: CGFloat, colorSpace: CGColorSpace
	) -> CGContext? {
		let context = CGContext(
			data: nil,
			width: max(1, Int((CGFloat(source.width) * scale).rounded())),
			height: max(1, Int((CGFloat(source.height) * scale).rounded())),
			bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
			bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
				| CGBitmapInfo.byteOrder32Little.rawValue)
		context?.interpolationQuality = .high
		return context
	}
}
