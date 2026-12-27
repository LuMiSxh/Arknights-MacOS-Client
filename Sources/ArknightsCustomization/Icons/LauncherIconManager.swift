// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import Observation

/// Applies the launcher's icon to both the running process and its app bundle.
///
/// `NSApplication.applicationIconImage` updates the current Dock process only, while
/// `NSWorkspace.setIcon` supplies Finder, Spotlight, and later launches. Keeping both writes
/// here prevents icon sources from drifting as themes and persisted choices are reapplied.
///
/// A development mark goes only on the running process and in-app icons. The bundle keeps the
/// unmarked image, so the icon that Finder returns later is never marked twice.
@MainActor
@Observable
package final class LauncherIconManager {
	package typealias BundleIconSetter = (NSImage?) -> Bool
	package typealias RunningIconSetter = (NSImage?) -> Void
	package typealias DefaultIconProvider = () -> NSImage

	private let setBundleIcon: BundleIconSetter
	private let setRunningIcon: RunningIconSetter
	private let defaultIcon: DefaultIconProvider
	private let developmentMarkColor: NSColor?

	package private(set) var currentIcon: NSImage
	@ObservationIgnored package var iconDidChange: ((NSImage) -> Void)?

	package convenience init(
		developmentMarkColor: NSColor? = nil,
		bundle: Bundle = .main,
		workspace: NSWorkspace = .shared
	) {
		let bundlePath = bundle.bundlePath
		let hasApplicationBundle = bundle.bundleURL.pathExtension == "app"
		self.init(
			setBundleIcon: { image in
				guard hasApplicationBundle else { return true }
				return workspace.setIcon(image, forFile: bundlePath, options: [])
			},
			setRunningIcon: { NSApp?.applicationIconImage = $0 },
			defaultIcon: { workspace.icon(forFile: bundlePath) },
			developmentMarkColor: developmentMarkColor
		)
	}

	package init(
		setBundleIcon: @escaping BundleIconSetter,
		setRunningIcon: @escaping RunningIconSetter,
		defaultIcon: @escaping DefaultIconProvider,
		developmentMarkColor: NSColor? = nil
	) {
		self.setBundleIcon = setBundleIcon
		self.setRunningIcon = setRunningIcon
		self.defaultIcon = defaultIcon
		self.developmentMarkColor = developmentMarkColor
		currentIcon = Self.marked(defaultIcon(), color: developmentMarkColor)
	}

	/// Shows the development mark in the Dock before any icon choice is applied. `NSApp` does
	/// not exist yet when the manager is created.
	package func showDevelopmentMark() {
		guard developmentMarkColor != nil else { return }
		setRunningIcon(currentIcon)
	}

	// `persistToBundle` guards
	// `NSWorkspace.setIcon`, which costs hundreds of ms — skip it when the caller already knows
	// the bundle icon is unchanged from a previous launch.
	// Returns `false` when Finder rejected the persistent app-bundle icon.
	@discardableResult
	func apply(_ image: NSImage, persistToBundle: Bool = true) -> Bool {
		let persisted = persistToBundle ? setBundleIcon(image) : true
		let shown = Self.marked(image, color: developmentMarkColor)
		setRunningIcon(shown)
		currentIcon = shown
		iconDidChange?(shown)
		return persisted
	}

	// Returns `false` when Finder rejected removal of the persistent custom icon.
	@discardableResult
	func reset() -> Bool {
		let persisted = setBundleIcon(nil)
		let resolvedDefault = Self.marked(defaultIcon(), color: developmentMarkColor)
		setRunningIcon(developmentMarkColor == nil ? nil : resolvedDefault)
		currentIcon = resolvedDefault
		iconDidChange?(resolvedDefault)
		return persisted
	}

	/// Draws a dot in the bottom trailing corner of the squircle, or returns `source` unchanged.
	private static func marked(_ source: NSImage, color: NSColor?) -> NSImage {
		guard let color else { return source }
		return NSImage(size: source.size, flipped: false) { @Sendable rect in
			source.draw(in: rect)
			let inset =
				(AppConstants.Icon.canvasDimension - AppConstants.Icon.squircleDimension)
				/ (2 * AppConstants.Icon.canvasDimension)
			let diameter = rect.width * AppConstants.Icon.developmentMarkDiameterRatio
			let ring = diameter * AppConstants.Icon.developmentMarkRingRatio
			let dot = NSBezierPath(
				ovalIn: NSRect(
					x: rect.maxX - rect.width * inset - diameter,
					y: rect.minY + rect.height * inset,
					width: diameter,
					height: diameter
				).insetBy(dx: ring / 2, dy: ring / 2))
			color.setFill()
			dot.fill()
			// A dark ring keeps the dot apart from warm icon artwork.
			NSColor.black.setStroke()
			dot.lineWidth = ring
			dot.stroke()
			return true
		}
	}
}
