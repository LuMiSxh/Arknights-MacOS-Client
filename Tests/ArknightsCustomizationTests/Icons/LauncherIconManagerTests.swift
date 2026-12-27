// SPDX-License-Identifier: MPL-2.0

import AppKit
import Testing

@testable import ArknightsCustomization

@MainActor
@Test
func developmentMarkShowsOnTheRunningIconAndNeverReachesTheBundle() throws {
	let artwork = NSImage(size: NSSize(width: 100, height: 100), flipped: false) { rect in
		NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1).setFill()
		rect.fill()
		return true
	}
	var bundleIcons: [NSImage?] = []
	var runningIcon: NSImage?
	let manager = LauncherIconManager(
		setBundleIcon: {
			bundleIcons.append($0)
			return true
		},
		setRunningIcon: { runningIcon = $0 },
		defaultIcon: { artwork },
		developmentMarkColor: NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
	)

	manager.apply(artwork)
	#expect(bundleIcons.last == .some(artwork))
	#expect(try markAndCenterRed(of: runningIcon) == [1, 0])
	#expect(try markAndCenterRed(of: manager.currentIcon) == [1, 0])

	runningIcon = nil
	manager.reset()
	#expect(try markAndCenterRed(of: runningIcon) == [1, 0])
}

/// The red channel inside the bottom trailing mark and at the center of the icon.
private func markAndCenterRed(of image: NSImage?) throws -> [CGFloat] {
	let bitmap = try #require(
		NSBitmapImageRep(
			bitmapDataPlanes: nil, pixelsWide: 100, pixelsHigh: 100, bitsPerSample: 8,
			samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
			bytesPerRow: 0, bitsPerPixel: 0))
	NSGraphicsContext.saveGraphicsState()
	defer { NSGraphicsContext.restoreGraphicsState() }
	NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
	try #require(image).draw(in: NSRect(x: 0, y: 0, width: 100, height: 100))
	// Bitmap rows count from the top.
	return try [(72, 72), (50, 50)].map { x, y in
		try #require(bitmap.colorAt(x: x, y: y)).redComponent.rounded()
	}
}
