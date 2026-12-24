// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import Foundation

extension CustomizationController {
	// The poster is made before anything is staged. Nothing is removed until the new video is
	// committed, so a failed import keeps the previous background.
	func applyCustomVideo(from url: URL, container: AppPaths.CustomVideoContainer) {
		let operationID = beginArtworkMutation()
		let started = ContinuousClock.now
		let posterEdge = posterMaximumEdge
		Task { [weak self] in
			guard let self else { return }
			defer { self.finishArtworkMutation(operationID) }
			do {
				let poster = try await CustomizationVideoIO.makePoster(
					of: url, maximumEdge: posterEdge)
				log.info(
					.customization, "video-poster-made",
					["elapsed": ContinuousClock.now - started, "bytes": poster.count])
				guard self.artworkOperationID == operationID else { return }
				await self.commitCustomVideo(
					from: url, container: container, poster: poster, operationID: operationID)
			} catch {
				guard self.artworkOperationID == operationID else { return }
				lifecycle.show(error)
			}
		}
	}

	// The still is shown full-window, so the poster matches the largest connected display in
	// backing pixels. The floor keeps a small display from shrinking it.
	private var posterMaximumEdge: Int {
		NSScreen.screens.reduce(AppConstants.Artwork.videoPosterMinimumDimension) { edge, screen in
			let size = screen.frame.size
			let pixels = max(size.width, size.height) * screen.backingScaleFactor
			return max(edge, Int(pixels.rounded(.up)))
		}
	}

	// An image wins over a video. An image import removes the video files only after it commits,
	// so a leftover video must never shadow the image.
	func persistedVideoURL() -> URL? {
		guard !FileManager.default.fileExists(atPath: paths.customArtwork.path) else { return nil }
		return paths.customVideoFiles.first { FileManager.default.fileExists(atPath: $0.path) }
	}

	// Two videos can share a first frame, so the file's size and date are part of the theme key.
	func videoThemeKey(posterKey: String, video: URL) throws -> String {
		let attributes = try FileManager.default.attributesOfItem(atPath: video.path)
		let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
		let modified = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
		return "\(posterKey).\(size).\(modified)"
	}

	func removeCustomVideoFiles() throws {
		for url in paths.customVideoFiles + [paths.customVideoPoster] {
			try CustomizationImageIO.removeIfPresent(url)
		}
	}

	private func commitCustomVideo(
		from source: URL,
		container: AppPaths.CustomVideoContainer,
		poster: Data,
		operationID: UUID
	) async {
		let videoURL = paths.customVideo(container)
		let posterStage = CustomizationImageIO.stagedURL(
			for: paths.customVideoPoster, operationID: operationID)
		let videoStage = CustomizationImageIO.stagedURL(for: videoURL, operationID: operationID)
		let stages = [posterStage, videoStage]
		let started = ContinuousClock.now
		do {
			let posterKey = try await CustomizationImageIO.prepareArtwork(
				poster, source: paths.customVideoPoster)
			let decoded = await CustomizationImageIO.decodeImage(poster)
			guard let decoded else { throw CustomizationError.invalidCustomVideo(source) }
			try await dataStager(poster, posterStage)
			try await CustomizationVideoIO.stageVideo(from: source, to: videoStage)
			log.info(
				.customization, "video-staged", ["elapsed": ContinuousClock.now - started])
			guard artworkOperationID == operationID else {
				discardVideoStages(stages)
				return
			}
			let themeKey = try videoThemeKey(posterKey: posterKey, video: videoStage)
			try CustomizationImageIO.commit(videoStage, to: videoURL)
			try removeSupersededBackground(keeping: videoURL)
			try CustomizationImageIO.commit(posterStage, to: paths.customVideoPoster)
			setHasPersistedCustomArtwork(true)
			customArtworkDidChange()
			let applied = setHeroBackground(
				.video(url: videoURL, poster: NSImage(cgImage: decoded, size: .zero)),
				themeCacheKey: themeKey)
			log.info(
				.customization, "video-hero-set",
				[
					"elapsed": ContinuousClock.now - started,
					"applied": applied,
				])
		} catch {
			discardVideoStages(stages)
			guard artworkOperationID == operationID else { return }
			lifecycle.show(error)
		}
	}

	// Removes the other containers and the image after the new video is committed. If a removal
	// fails, the new video is discarded so the previous background stays in place.
	private func removeSupersededBackground(keeping videoURL: URL) throws {
		do {
			for url in paths.customVideoFiles where url != videoURL {
				try CustomizationImageIO.removeIfPresent(url)
			}
			try CustomizationImageIO.removeIfPresent(paths.customArtwork)
		} catch {
			CustomizationImageIO.discard(videoURL, log: log)
			throw error
		}
	}

	private func discardVideoStages(_ stages: [URL]) {
		for stage in stages {
			CustomizationImageIO.discard(stage, log: log)
		}
	}
}
