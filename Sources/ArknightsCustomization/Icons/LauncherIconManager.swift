// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import Dispatch
import Observation
import Synchronization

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
	package typealias BundleIconSetter = BundleIconWriter.Setter
	package typealias RunningIconSetter = (NSImage?) -> Void
	package typealias DefaultIconProvider = () -> NSImage

	private let bundleWriter: BundleIconWriter
	private let setRunningIcon: RunningIconSetter
	private let defaultIcon: DefaultIconProvider
	private let developmentMarkColor: NSColor?

	package private(set) var currentIcon: NSImage
	/// Whether this session already removed the bundle icon and has applied no other icon since.
	@ObservationIgnored private var isReset = false
	@ObservationIgnored private let shownIcon = TaskSlot()
	@ObservationIgnored package var iconDidChange: ((NSImage) -> Void)?

	package convenience init(
		developmentMarkColor: NSColor? = nil,
		bundle: Bundle = .main
	) {
		let bundlePath = bundle.bundlePath
		let hasApplicationBundle = bundle.bundleURL.pathExtension == "app"
		self.init(
			setBundleIcon: { image in
				guard hasApplicationBundle else { return true }
				return NSWorkspace.shared.setIcon(
					image.map(iconFamily(of:)), forFile: bundlePath, options: [])
			},
			setRunningIcon: { NSApp?.applicationIconImage = $0 },
			defaultIcon: { NSWorkspace.shared.icon(forFile: bundlePath) },
			developmentMarkColor: developmentMarkColor
		)
	}

	package init(
		setBundleIcon: @escaping BundleIconSetter,
		setRunningIcon: @escaping RunningIconSetter,
		defaultIcon: @escaping DefaultIconProvider,
		developmentMarkColor: NSColor? = nil
	) {
		bundleWriter = BundleIconWriter(setIcon: setBundleIcon)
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

	/// Shows `image` in the running process only, for a bundle that already has it.
	/// Returns `false` when a newer icon replaced it before it was ready.
	@discardableResult
	func show(_ image: NSImage) async -> Bool {
		guard let source = image.copy() as? NSImage else { return false }
		let token = shownIcon.begin()
		let rendered = await Self.runningIcon(
			from: RenderedIcon(source), markColor: developmentMarkColor)
		guard shownIcon.owns(token) else { return false }
		isReset = false
		present(rendered.image)
		setRunningIcon(rendered.image)
		return true
	}

	/// Shows `image`, then saves it to the bundle off the main actor.
	@discardableResult
	func apply(_ image: NSImage) async -> BundleIconWriter.Outcome {
		guard await show(image) else { return .superseded }
		return await bundleWriter.write(image)
	}

	/// Removes the bundle icon before it returns, after a write that is still running.
	/// Returns `false` when Finder rejected the removal.
	@discardableResult
	func reset() -> Bool {
		shownIcon.invalidate()
		isReset = bundleWriter.removeNow()
		showDefault()
		return isReset
	}

	/// Removes the bundle icon off the main actor. Does nothing when it is already removed.
	@discardableResult
	func resetIfNeeded() async -> BundleIconWriter.Outcome {
		let token = shownIcon.begin()
		guard !isReset else { return .written }
		let outcome = await bundleWriter.write(nil)
		guard shownIcon.owns(token) else { return .superseded }
		isReset = outcome == .written
		showDefault()
		return outcome
	}

	/// Waits for a bundle write that is running and drops the ones behind it, so quitting never
	/// leaves half an icon.
	package func finishBundleWrites() {
		bundleWriter.finish()
	}

	private func showDefault() {
		let resolvedDefault = Self.marked(defaultIcon(), color: developmentMarkColor)
		setRunningIcon(developmentMarkColor == nil ? nil : resolvedDefault)
		present(resolvedDefault)
	}

	private func present(_ icon: NSImage) {
		currentIcon = icon
		iconDidChange?(icon)
	}

	/// AppKit draws the running icon twice on the main actor at the full size of the image, so it
	/// gets one of Dock size instead of the bundle's icon.
	@concurrent
	private static func runningIcon(
		from source: RenderedIcon, markColor: NSColor?
	) async -> RenderedIcon {
		let full = source.image.size
		let ratio = AppConstants.Icon.runningIconDimension / max(full.width, full.height, 1)
		let size = NSSize(width: full.width * ratio, height: full.height * ratio)
		let marked = marked(source.image, color: markColor)
		return RenderedIcon(
			RGBABitmap.image(size: size, scale: AppConstants.Icon.renderScale) { context in
				context.imageInterpolation = .high
				marked.draw(in: NSRect(origin: .zero, size: size))
			} ?? marked)
	}

	/// Draws a dot in the bottom trailing corner of the squircle, or returns `source` unchanged.
	private nonisolated static func marked(_ source: NSImage, color: NSColor?) -> NSImage {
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

/// Draws `icon` once for every size of a macOS icon file.
///
/// Given a single large bitmap, `NSWorkspace.setIcon` passes sizes to IconServices that it does not
/// accept. Each one is logged as a fault, and macOS stops the whole process for about 50 ms to
/// take a snapshot of it. With the exact sizes nothing is logged, and the write is faster.
private func iconFamily(of icon: NSImage) -> NSImage {
	let family = NSImage(size: icon.size)
	for points in AppConstants.Icon.familyDimensions {
		for scale in [1, AppConstants.Icon.renderScale] {
			let size = NSSize(width: points, height: points)
			let bitmap = RGBABitmap.render(
				pixelsWide: Int(points * scale), pixelsHigh: Int(points * scale), size: size
			) { context in
				context.imageInterpolation = .high
				icon.draw(in: NSRect(origin: .zero, size: size))
			}
			if let bitmap { family.addRepresentation(bitmap) }
		}
	}
	return family
}

/// Saves bundle icons in order on one queue, and skips a request once a newer one exists.
///
/// `NSWorkspace.setIcon` encodes every icon size, which blocks its thread for up to hundreds of
/// milliseconds. Apple documents it as safe on any thread, but on only one thread at a time.
package final class BundleIconWriter: Sendable {
	package typealias Setter = @Sendable (NSImage?) -> Bool

	package enum Outcome: Sendable {
		case written
		/// Finder refused the icon.
		case rejected
		/// A newer request replaced this one before its write started.
		case superseded
	}

	private let setIcon: Setter
	private let queue = DispatchQueue(label: "launcher.bundle-icon", qos: .utility)
	private let latestRequest = Mutex<UInt64>(0)

	init(setIcon: @escaping Setter) {
		self.setIcon = setIcon
	}

	/// `nil` removes the icon. Runs on the caller's actor up to the queue, so requests keep the
	/// caller's order.
	nonisolated(nonsending) func write(_ image: NSImage?) async -> Outcome {
		let request = beginRequest()
		// The Dock draws the original while the queue encodes, and an NSImage serves one thread.
		let copy = image.flatMap { $0.copy() as? NSImage }.map(RenderedIcon.init)
		return await withCheckedContinuation { continuation in
			queue.async { [self] in
				guard latestRequest.withLock({ $0 }) == request else {
					continuation.resume(returning: .superseded)
					return
				}
				continuation.resume(returning: setIcon(copy?.image) ? .written : .rejected)
			}
		}
	}

	func removeNow() -> Bool {
		_ = beginRequest()
		return queue.sync { setIcon(nil) }
	}

	func finish() {
		_ = beginRequest()
		queue.sync {}
	}

	private func beginRequest() -> UInt64 {
		latestRequest.withLock { latest in
			latest += 1
			return latest
		}
	}
}
