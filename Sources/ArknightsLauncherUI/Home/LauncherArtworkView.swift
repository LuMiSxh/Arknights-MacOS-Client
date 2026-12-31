// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsCustomization
import ArknightsDesignSystem
import SwiftUI

/// The Home artwork: the hero background, or the bundled picture while there is none.
struct LauncherArtworkView: View {
	@Environment(\.launcherTheme) private var theme
	let customization: CustomizationController
	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@Environment(\.decorativeMotionEnabled) private var decorativeMotionEnabled

	var body: some View {
		ArtworkLayerHost(
			artwork: artwork,
			change: reduceMotion ? .fade : .melt,
			// Same gate as ContinuousMotion: the video runs only while decorative motion does.
			playsVideo: decorativeMotionEnabled && !reduceMotion,
			onAppear: { customization.markArtworkOnScreen() }
		)
		.background(theme.sheetSolid)
		.accessibilityElement()
		.accessibilityLabel("Arknights artwork")
		.accessibilityAddTraits(.isImage)
	}

	/// Nothing while the saved artwork loads, so the bundled picture is decoded only when it is
	/// going to be seen.
	private var artwork: ArtworkLayerView.Artwork? {
		let id = customization.activeThemeCacheKey ?? "artwork"
		switch customization.heroBackground {
		case .image(let image):
			return Self.artwork(id: id, still: image)
		case .video(let url, let poster):
			return Self.artwork(id: id, still: poster, video: url)
		case nil:
			guard customization.hasCompletedInitialArtworkLoad else { return nil }
			return customization.fallbackArtwork.flatMap { Self.artwork(id: "fallback", still: $0) }
		}
	}

	private static func artwork(
		id: String, still: NSImage, video: URL? = nil
	) -> ArtworkLayerView.Artwork? {
		still.cgImage(forProposedRect: nil, context: nil, hints: nil)
			.map { ArtworkLayerView.Artwork(id: id, still: $0, video: video) }
	}
}

private struct ArtworkLayerHost: NSViewRepresentable {
	let artwork: ArtworkLayerView.Artwork?
	let change: ArtworkLayerView.Change
	let playsVideo: Bool
	let onAppear: () -> Void

	func makeNSView(context: Context) -> ArtworkLayerView {
		let view = ArtworkLayerView()
		view.onAppear = onAppear
		return view
	}

	func updateNSView(_ view: ArtworkLayerView, context: Context) {
		view.setPlaysVideo(playsVideo)
		if let artwork { view.show(artwork, change: change) }
	}

	static func dismantleNSView(_ view: ArtworkLayerView, coordinator: Void) {
		view.stop()
	}
}
