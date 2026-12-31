// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsDesignSystem

/// Shows the Home artwork and melts a new one in over the old one.
///
/// Core Animation runs the melt, so it keeps its pace while the main actor is busy. A picture stays
/// opaque under the ones that arrive after it until the newest has settled, so a change in the
/// middle of a melt never uncovers the background.
final class ArtworkLayerView: NSView {
	/// What the view shows. `id` changes exactly when the picture does.
	struct Artwork {
		let id: String
		let still: CGImage
		var video: URL?
	}

	enum Change {
		case fade, melt
	}

	/// Called whenever a new artwork is on screen or starts to appear.
	var onAppear: (() -> Void)?

	private var stack = ArtworkLayerStack<ArtworkLayer>()
	private let rendering = TaskSlot()
	private var requestedID: String?
	private var playsVideo = false

	override init(frame: NSRect) {
		super.init(frame: frame)
		wantsLayer = true
		layer?.masksToBounds = true
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// SwiftUI owns the clicks on Home.
	override func hitTest(_ point: NSPoint) -> NSView? { nil }

	override func layout() {
		super.layout()
		CATransaction.withoutActions {
			for layer in stack.layers { layer.setFrame(bounds) }
		}
	}

	func setPlaysVideo(_ plays: Bool) {
		playsVideo = plays
		for layer in stack.layers { layer.video?.setPlaying(plays) }
	}

	func show(_ artwork: Artwork, change: Change) {
		guard artwork.id != requestedID else { return }
		requestedID = artwork.id
		let previous = stack.layers.last
		let pixels = Self.largestDisplayPixels
		let colorSpace =
			window?.screen?.colorSpace?.cgColorSpace ?? CGColorSpaceCreateDeviceRGB()
		rendering.replace { [weak self] token in
			let picture = await ArtworkRendition.render(
				artwork.still, covering: pixels, colorSpace: colorSpace)
			var veil = previous?.soft
			if veil == nil, change == .melt, let previous {
				veil = await ArtworkRendition.soften(previous.still, colorSpace: colorSpace)
			}
			guard let self, rendering.owns(token) else { return }
			let next = ArtworkLayer(
				still: picture?.sharp ?? artwork.still, soft: picture?.soft, video: artwork.video)
			defer { onAppear?() }
			guard let previous, isOnScreen else {
				CATransaction.withoutActions { add(next) }
				settle(next.id)
				return
			}
			CATransaction.withoutActions {
				self.settle(next.id)
			} _: {
				add(next)
				if change == .melt {
					previous.soften(into: veil)
					next.meltIn()
				} else {
					next.fadeIn()
				}
			}
		}
	}

	func stop() {
		rendering.invalidate()
		for layer in stack.removeAll() { layer.remove() }
	}

	private var isOnScreen: Bool {
		window?.occlusionState.contains(.visible) ?? false
	}

	/// The window can move to any display, so the artwork is prepared once for the largest.
	private static var largestDisplayPixels: CGSize {
		NSScreen.screens.reduce(.zero) { largest, screen in
			let size = screen.convertRectToBacking(screen.frame).size
			return CGSize(
				width: max(largest.width, size.width), height: max(largest.height, size.height))
		}
	}

	private func add(_ next: ArtworkLayer) {
		next.setFrame(bounds)
		layer?.addSublayer(next.root)
		stack.push(next)
	}

	private func settle(_ id: ArtworkLayer.ID) {
		guard let settled = stack.settle(id) else { return }
		CATransaction.withoutActions {
			for layer in settled.dropped { layer.remove() }
			settled.top.finishTransition(playsVideo: playsVideo)
		}
	}
}

/// One artwork: the picture, its blurred copy while it melts, and its video once it has settled.
final class ArtworkLayer: Identifiable {
	let root = CALayer()
	let still: CGImage
	let soft: CGImage?
	private(set) var video: LauncherVideoBackground?
	private let videoURL: URL?
	private let picture = CALayer()
	private var veils: [CALayer] = []

	init(still: CGImage, soft: CGImage?, video: URL?) {
		self.still = still
		self.soft = soft
		videoURL = video
		picture.contents = still
		picture.contentsGravity = .resizeAspectFill
		root.addSublayer(picture)
	}

	func setFrame(_ frame: CGRect) {
		root.frame = frame
		for layer in root.sublayers ?? [] { layer.frame = root.bounds }
	}

	/// Appears as a blur first and turns sharp over it.
	func meltIn() {
		if let veil = makeVeil(soft) {
			root.insertSublayer(veil, below: picture)
			appear(veil, during: LauncherMotion.LayerTransition.artworkBlending)
		}
		appear(picture, during: LauncherMotion.LayerTransition.artworkSharpening)
	}

	/// Turns into its own blur, under the artwork that replaces it.
	func soften(into image: CGImage?) {
		guard let veil = makeVeil(image) else { return }
		root.addSublayer(veil)
		appear(veil, during: LauncherMotion.LayerTransition.artworkSoftening)
	}

	func fadeIn() {
		appear(root, during: 0...1, of: LauncherMotion.LayerTransition.fadeDuration)
	}

	/// The poster melts, not the video: an animation that starts before a player layer has its
	/// first frame can leave the video out.
	func finishTransition(playsVideo: Bool) {
		for veil in veils { veil.removeFromSuperlayer() }
		veils.removeAll()
		guard video == nil, let videoURL else { return }
		let background = LauncherVideoBackground(url: videoURL)
		background.layer.frame = root.bounds
		root.addSublayer(background.layer)
		background.setPlaying(playsVideo)
		video = background
	}

	func remove() {
		video?.stop()
		root.removeFromSuperlayer()
	}

	private func makeVeil(_ image: CGImage?) -> CALayer? {
		guard let image else { return nil }
		let veil = CALayer()
		veil.contents = image
		veil.contentsGravity = .resizeAspectFill
		veil.frame = root.bounds
		veils.append(veil)
		return veil
	}

	private func appear(
		_ layer: CALayer, during range: ClosedRange<Double>,
		of duration: TimeInterval = LauncherMotion.LayerTransition.artworkDuration
	) {
		let fade = CAKeyframeAnimation(keyPath: #keyPath(CALayer.opacity))
		fade.values = [0, 0, 1, 1]
		fade.keyTimes = [0, range.lowerBound, range.upperBound, 1].map { NSNumber(value: $0) }
		fade.timingFunctions = [.linear, .easeInEaseOut, .linear]
			.map(CAMediaTimingFunction.init(name:))
		fade.duration = duration
		fade.prefersFullFrameRate()
		layer.add(fade, forKey: "appear")
	}
}

/// Artworks on screen, bottom first. A new one appears over the others, which stay opaque
/// until it has settled, so the background never shows through.
struct ArtworkLayerStack<Layer: Identifiable> {
	private(set) var layers: [Layer] = []

	mutating func push(_ layer: Layer) {
		layers.append(layer)
	}

	/// Drops the layers under the newest one. Returns nil for a transition that ends while a newer
	/// layer is still appearing over it.
	mutating func settle(_ id: Layer.ID) -> (top: Layer, dropped: [Layer])? {
		guard let top = layers.last, top.id == id else { return nil }
		let dropped = Array(layers.dropLast())
		layers = [top]
		return (top, dropped)
	}

	mutating func removeAll() -> [Layer] {
		defer { layers = [] }
		return layers
	}
}
