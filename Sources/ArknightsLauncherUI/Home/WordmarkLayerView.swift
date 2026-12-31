// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsCustomization
import ArknightsDesignSystem
import SwiftUI

/// Draws the Home wordmark and plays the change from one server's logo to the next.
///
/// The frames of a change are made off the main actor and handed to Core Animation as a whole. The
/// ink lies behind the shape, so its colour can follow the artwork in the middle of a morph.
final class WordmarkLayerView: NSView {
	struct Wordmark {
		let region: GameRegion
		let logo: OfficialLogoStore.State
		/// Drawn in place of a logo that does not load.
		let text: String
		let ink: NSColor
	}

	/// Two pixels per point. The canvas is fixed, so a morph costs the same on every display.
	private static let scale: CGFloat = 2
	private static let emptyShape = WordmarkShape(
		width: Int(LauncherTokens.Layout.wordmarkWidth * scale),
		height: Int(LauncherTokens.Layout.wordmarkHeight * scale))

	private struct Playback {
		let id = UUID()
		let frames: [WordmarkShape]
		let start: CFTimeInterval
		let duration: TimeInterval

		func frame(at time: CFTimeInterval) -> WordmarkShape? {
			let index = Int((time - start) / duration * Double(frames.count))
			return frames.indices.contains(index) ? frames[index] : frames.last
		}
	}

	private let shadowLayer = CALayer()
	private let inkLayer = CALayer()
	private let shapeLayer = CALayer()
	private let loading = TaskSlot()
	private let clock: any Clock<Duration>
	private var sequence = WordmarkSequence<GameRegion, WordmarkShape>()
	private var requested: (region: GameRegion, logo: OfficialLogoStore.State)?
	private var playback: Playback?

	init(clock: any Clock<Duration> = ContinuousClock()) {
		self.clock = clock
		super.init(frame: .zero)
		wantsLayer = true
		shadowLayer.shadowColor = NSColor(LauncherVisuals.Shade.wordmarkShadow).cgColor
		shadowLayer.shadowOpacity = 1
		shadowLayer.shadowRadius = LauncherTokens.Layout.wordmarkShadowRadius
		shadowLayer.shadowOffset = CGSize(
			width: 0, height: -LauncherTokens.Layout.wordmarkShadowYOffset)
		shadowLayer.frame = CGRect(
			x: 0, y: 0, width: LauncherTokens.Layout.wordmarkWidth,
			height: LauncherTokens.Layout.wordmarkHeight)
		inkLayer.frame = shadowLayer.bounds
		shapeLayer.frame = shadowLayer.bounds
		inkLayer.mask = shapeLayer
		shadowLayer.addSublayer(inkLayer)
		layer?.addSublayer(shadowLayer)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// SwiftUI owns the clicks on Home.
	override func hitTest(_ point: NSPoint) -> NSView? { nil }

	/// Returns the change it starts, or nil when `wordmark` is already the newest one.
	@discardableResult
	func show(_ wordmark: Wordmark, reduceMotion: Bool) -> Task<Void, Never>? {
		setInk(wordmark.ink)
		guard requested?.region != wordmark.region || requested?.logo != wordmark.logo else {
			return nil
		}
		requested = (wordmark.region, wordmark.logo)
		return loading.replace { [weak self, clock] token in
			let next: WordmarkSequence<GameRegion, WordmarkShape>.Wordmark
			switch wordmark.logo {
			case .available(let logo):
				next = .logo(await Self.shape(of: logo, on: Self.emptyShape))
			case .loading:
				// The previous logo stays for a moment, so there is a shape to flow from. After
				// that it would name the wrong server.
				do {
					try await clock.sleep(
						for: AppConstants.Artwork.wordmarkHoldLimit, tolerance: nil)
				} catch {
					return
				}
				next = .empty
			case .failed:
				next = .text(Self.shape(of: wordmark.text))
			}
			guard let self, loading.owns(token) else { return }
			let target = next.shape ?? Self.emptyShape
			let shown = held == Self.emptyShape ? nil : held
			switch sequence.step(to: next, server: wordmark.region, from: shown) {
			case .none: break
			case .fade: await play(to: target, morphs: false, token: token)
			case .morph: await play(to: target, morphs: !reduceMotion, token: token)
			}
		}
	}

	func stop() {
		loading.invalidate()
	}

	private func play(to target: WordmarkShape, morphs: Bool, token: TaskSlot.Token) async {
		guard window?.occlusionState.contains(.visible) == true else {
			playback = nil
			CATransaction.withoutActions { hold(target) }
			return
		}
		let current = freeze()
		let duration =
			morphs
			? LauncherMotion.LayerTransition.wordmarkDuration
			: LauncherMotion.LayerTransition.fadeDuration
		let count = Int(duration * LauncherMotion.LayerTransition.framesPerSecond)
		let frames =
			morphs
			? await WordmarkTransition.morph(from: current, to: target, count: count)
			: await WordmarkTransition.fade(from: current, to: target, count: count)
		let masks = await Self.masks(of: frames)
		guard loading.owns(token) else { return }

		let animation = CAKeyframeAnimation(keyPath: #keyPath(CALayer.contents))
		animation.values = masks
		animation.calculationMode = .discrete
		animation.duration = duration
		animation.prefersFullFrameRate()
		let playback = Playback(frames: frames, start: CACurrentMediaTime(), duration: duration)
		self.playback = playback
		CATransaction.withoutActions {
			// The baked frames are only needed for an interruption.
			if self.playback?.id == playback.id { self.playback = nil }
		} _: {
			hold(target)
			shapeLayer.add(animation, forKey: "shape")
		}
	}

	/// Stops a running change on the frame it shows, and returns that shape. The next change starts
	/// there, a few milliseconds later.
	private func freeze() -> WordmarkShape {
		guard let frame = playback?.frame(at: CACurrentMediaTime()) else {
			return held
		}
		playback = nil
		CATransaction.withoutActions { hold(frame) }
		return frame
	}

	/// The shape at rest, which a running change ends on.
	private(set) lazy var held = Self.emptyShape

	/// Shows `shape` at rest.
	private func hold(_ shape: WordmarkShape) {
		held = shape
		shapeLayer.removeAnimation(forKey: "shape")
		shapeLayer.contents = shape.mask
	}

	private func setInk(_ ink: NSColor) {
		let color = ink.cgColor
		guard inkLayer.backgroundColor != color else { return }
		let previous = inkLayer.presentation()?.backgroundColor ?? inkLayer.backgroundColor
		CATransaction.withoutActions {
			inkLayer.backgroundColor = color
			guard let previous, window?.occlusionState.contains(.visible) == true else { return }
			let change = CABasicAnimation(keyPath: #keyPath(CALayer.backgroundColor))
			change.fromValue = previous
			change.duration = LauncherMotion.LayerTransition.fadeDuration
			inkLayer.add(change, forKey: "ink")
		}
	}

	private static func shape(of text: String) -> WordmarkShape {
		let renderer = ImageRenderer(
			content: Text(text)
				.font(LauncherTokens.Typography.wordmark)
				.minimumScaleFactor(0.7)
				.lineLimit(1)
				.frame(
					width: LauncherTokens.Layout.wordmarkWidth,
					height: LauncherTokens.Layout.wordmarkHeight, alignment: .leading))
		renderer.scale = scale
		return renderer.cgImage.map {
			WordmarkShape($0, width: emptyShape.width, height: emptyShape.height)
		} ?? emptyShape
	}

	@concurrent
	private static func masks(of frames: [WordmarkShape]) async -> [CGImage] {
		frames.compactMap(\.mask)
	}

	@concurrent
	private static func shape(of logo: CGImage, on canvas: WordmarkShape) async -> WordmarkShape {
		WordmarkShape(logo, width: canvas.width, height: canvas.height)
	}
}
