// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsCustomization
import ArknightsDesignSystem
import SwiftUI

struct LauncherArtworkView: View {
	@Environment(\.launcherTheme) private var theme
	let customization: CustomizationController
	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@Environment(\.decorativeMotionEnabled) private var decorativeMotionEnabled
	// The very first artwork this view ever shows is revealed instantly (it was loaded while
	// the window was still covered) — only later live updates get the crossfade.
	@State private var hasShownArtworkBefore = false
	@State private var stack = ArtworkLayerStack()

	var body: some View {
		GeometryReader { proxy in
			ZStack {
				ForEach(stack.layers) { layer in
					artwork(layer.content)
						.transition(.opacity)
				}
			}
			.frame(width: proxy.size.width, height: proxy.size.height)
			.clipped()
			.onChange(of: artworkIdentity, initial: true) { _, _ in
				showCurrentArtwork()
			}
		}
	}

	private var artworkIdentity: String {
		customization.activeThemeCacheKey
			?? (customization.heroBackground == nil ? "fallback" : "artwork")
	}

	private var currentContent: ArtworkLayer.Content {
		if let background = customization.heroBackground {
			return .hero(background)
		}
		return .fallback
	}

	private func showCurrentArtwork() {
		let layer = ArtworkLayer(content: currentContent)
		let crossfades = hasShownArtworkBefore
		if customization.heroBackground != nil { hasShownArtworkBefore = true }
		guard crossfades else {
			stack.replace(with: layer)
			return
		}
		withAnimation(LauncherMotion.animation(for: .artwork, reduceMotion: reduceMotion)) {
			stack.push(layer)
		} completion: {
			stack.settle(layer.id)
		}
	}

	@ViewBuilder
	private func artwork(_ content: ArtworkLayer.Content) -> some View {
		switch content {
		case .hero(.image(let image)):
			Image(nsImage: image)
				.resizable()
				.scaledToFill()
				.accessibilityLabel("Arknights artwork")
		case .hero(.video(let url, let poster)):
			ZStack {
				// Visible only before the player layer draws its first frame and when the video
				// cannot play; the opaque layer covers it while playing or paused.
				Image(nsImage: poster)
					.resizable()
					.scaledToFill()
				// Same gate as ContinuousMotion: the video runs only while decorative motion does.
				LauncherVideoBackground(
					url: url, isPlaying: decorativeMotionEnabled && !reduceMotion
				)
				.accessibilityHidden(true)
			}
			.accessibilityLabel("Arknights artwork")
		case .fallback:
			fallbackArtwork
				.accessibilityLabel("Arknights artwork")
		}
	}

	@ViewBuilder
	private var fallbackArtwork: some View {
		if let image = customization.fallbackArtwork {
			Image(nsImage: image)
				.resizable()
				.scaledToFill()
		} else {
			theme.sheetSolid
		}
	}
}

/// One artwork as it was shown. A layer keeps its own picture while a newer one fades in over it.
struct ArtworkLayer: Identifiable {
	enum Content {
		case hero(HeroBackground)
		/// Read live, because the fallback image can load after the layer appears.
		case fallback
	}

	let id = UUID()
	let content: Content
}

/// Artwork layers, bottom first. A new layer fades in over the others, which stay opaque until it
/// finishes; `settle` then drops the layers beneath it.
struct ArtworkLayerStack {
	private(set) var layers: [ArtworkLayer] = []

	mutating func replace(with layer: ArtworkLayer) {
		layers = [layer]
	}

	mutating func push(_ layer: ArtworkLayer) {
		layers.append(layer)
	}

	/// Ignores a fade that ends after a newer layer arrived: that newer layer is still fading in.
	mutating func settle(_ id: ArtworkLayer.ID) {
		guard let top = layers.last, top.id == id else { return }
		layers = [top]
	}
}
