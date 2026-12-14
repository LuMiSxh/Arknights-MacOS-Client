// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsInfrastructure
import Foundation

extension ArtworkCache {
	package struct EndfieldBackgroundAssets: Sendable {
		package let cacheKey: String
		package let stillData: Data
		package let videoURL: URL?
	}

	private static let endfieldAllowedHosts: Set<String> = [
		"gl-utils-public.hg-cdn.com",
		"launcher.hg-cdn.com",
		"beyond.hg-cdn.com",
		"web-static.hg-cdn.com",
	]

	package nonisolated static func endfieldRedirectValidator() -> @Sendable (URL) -> Bool {
		{ url in
			guard url.scheme?.lowercased() == "https",
				url.user == nil,
				url.password == nil,
				url.port == nil,
				let host = url.host?.lowercased()
			else { return false }
			return endfieldAllowedHosts.contains(host)
		}
	}

	package nonisolated func cachedEndfieldBackground() throws -> EndfieldBackgroundAssets? {
		let pointerURL = endfieldActiveKeyURL()
		guard FileManager.default.fileExists(atPath: pointerURL.path) else { return nil }
		let key = try String(contentsOf: pointerURL, encoding: .utf8)
		guard !key.isEmpty, Self.safeEndfieldCacheKey(key) == key else { return nil }
		let stillURL = endfieldStillURL(for: key)
		guard FileManager.default.fileExists(atPath: stillURL.path) else { return nil }
		let data = try BoundedFileReader.readRegularFile(
			at: stillURL, maximumBytes: AppConstants.Artwork.launcherMaximumBytes)
		guard !data.isEmpty else { return nil }
		let videoURL = endfieldVideoURL(for: key)
		let existingVideo = FileManager.default.fileExists(atPath: videoURL.path) ? videoURL : nil
		return EndfieldBackgroundAssets(cacheKey: key, stillData: data, videoURL: existingVideo)
	}

	package nonisolated func cachedEndfieldLogoData() throws -> Data? {
		let url = endfieldLogoCacheURL()
		guard FileManager.default.fileExists(atPath: url.path) else { return nil }
		let data = try BoundedFileReader.readRegularFile(
			at: url, maximumBytes: AppConstants.Artwork.officialLogoMaximumBytes)
		return data.isEmpty ? nil : data
	}

	package func endfieldLogoData() async throws -> Data? {
		let cachedURL = endfieldLogoCacheURL()
		do {
			let data = try BoundedFileReader.readRegularFile(
				at: cachedURL, maximumBytes: AppConstants.Artwork.officialLogoMaximumBytes)
			if !data.isEmpty, NSImage(data: data) != nil { return data }
		} catch {
			// Fall through and fetch the official wordmark.
		}
		var request = URLRequest(url: AppConstants.Endfield.officialLogoURL)
		request.cachePolicy = .reloadRevalidatingCacheData
		let result = try await endfieldFetcher().fetch(
			[request],
			policy: HTTPFetchPolicy(
				maximumBytes: AppConstants.Artwork.officialLogoMaximumBytes,
				attemptsPerCandidate: AppConstants.Network.maxDownloadAttempts,
				backoffStep: AppConstants.Network.retryBackoffStep
			),
			redirectValidator: Self.endfieldRedirectValidator()
		)
		guard !result.data.isEmpty, NSImage(data: result.data) != nil else {
			throw LauncherError.invalidResponse
		}
		try FileManager.default.createDirectory(
			at: cacheDirectory, withIntermediateDirectories: true)
		try result.data.write(to: cachedURL, options: .atomic)
		return result.data
	}

	/// Downloads and caches Endfield's official still poster and optional looping MP4 video.
	/// Returns the still image immediately when video is absent or fails validation.
	package func endfieldBackground(
		for branding: LauncherBranding
	) async throws
		-> EndfieldBackgroundAssets?
	{
		guard let imageURL = branding.launcherBackgroundImage else { return nil }
		let rawKey = branding.launcherBackgroundImageCRC64 ?? imageURL.lastPathComponent
		let key = Self.safeEndfieldCacheKey(rawKey)
		guard !key.isEmpty else { return nil }

		try FileManager.default.createDirectory(
			at: cacheDirectory, withIntermediateDirectories: true)
		let stillURL = endfieldStillURL(for: key)
		var cachedStill: Data?
		if FileManager.default.fileExists(atPath: stillURL.path) {
			do {
				let existing = try BoundedFileReader.readRegularFile(
					at: stillURL, maximumBytes: AppConstants.Artwork.launcherMaximumBytes)
				if !existing.isEmpty, NSImage(data: existing) != nil {
					cachedStill = existing
				}
			} catch {
				// Refetch damaged still below.
			}
		}
		let stillData: Data
		if let cachedStill {
			stillData = cachedStill
		} else {
			var request = URLRequest(url: imageURL)
			request.cachePolicy = .reloadRevalidatingCacheData
			let result = try await endfieldFetcher().fetch(
				[request],
				policy: HTTPFetchPolicy(
					maximumBytes: AppConstants.Artwork.launcherMaximumBytes,
					attemptsPerCandidate: AppConstants.Network.maxDownloadAttempts,
					backoffStep: AppConstants.Network.retryBackoffStep
				),
				redirectValidator: Self.endfieldRedirectValidator()
			)
			guard !result.data.isEmpty, NSImage(data: result.data) != nil else {
				throw LauncherError.invalidResponse
			}
			try result.data.write(to: stillURL, options: .atomic)
			stillData = result.data
		}

		var resolvedVideoURL: URL?
		if let remoteVideo = branding.launcherBackgroundVideo,
			Self.endfieldRedirectValidator()(remoteVideo)
		{
			let cachedVideo = endfieldVideoURL(for: key)
			if FileManager.default.fileExists(atPath: cachedVideo.path) {
				resolvedVideoURL = cachedVideo
			} else {
				do {
					try await downloadEndfieldVideo(from: remoteVideo, to: cachedVideo)
					resolvedVideoURL = cachedVideo
				} catch {
					// Keep the still WebP poster if video download fails or exceeds the 256 MiB cap.
					resolvedVideoURL = nil
				}
			}
		}

		try key.write(to: endfieldActiveKeyURL(), atomically: true, encoding: .utf8)
		return EndfieldBackgroundAssets(
			cacheKey: key, stillData: stillData, videoURL: resolvedVideoURL)
	}

	private func downloadEndfieldVideo(from url: URL, to destination: URL) async throws {
		let chunkSession = HTTPChunkSession(
			configuration: .default,
			redirectValidator: Self.endfieldRedirectValidator(),
			maximumBufferedBytes: AppConstants.Network.maximumBufferedStreamBytes
		)
		let partial = destination.deletingLastPathComponent()
			.appending(path: destination.lastPathComponent + ".part")
		let (handle, _) = try PartialDownloadFile.open(at: partial)
		var written: Int64 = 0
		do {
			try handle.truncate(atOffset: 0)
			let stream = chunkSession.stream(for: URLRequest(url: url))
			for try await event in stream.events {
				switch event {
				case .response(let response):
					guard response.statusCode == 200 else {
						throw HTTPFetchError.unexpectedStatus(response.statusCode, url)
					}
				case .data(let chunk):
					written += Int64(chunk.count)
					guard written <= Int64(AppConstants.Endfield.backgroundVideoMaximumBytes) else {
						throw HTTPTransportError.responseTooLarge(
							url, maximumBytes: AppConstants.Endfield.backgroundVideoMaximumBytes)
					}
					try handle.write(contentsOf: chunk)
					stream.acknowledge(chunk.count)
				}
			}
			try handle.close()
			guard written > 0 else { throw LauncherError.invalidResponse }
			guard rename(partial.path, destination.path) == 0 else {
				throw POSIXError(.init(rawValue: errno) ?? .EIO)
			}
		} catch {
			// best effort: close partial video handle
			try? handle.close()
			// best effort: remove app-owned partial video download
			try? FileManager.default.removeItem(at: partial)
			throw error
		}
	}

	private nonisolated func endfieldActiveKeyURL() -> URL {
		cacheDirectory.appending(path: "active-endfield.txt")
	}

	private nonisolated func endfieldStillURL(for key: String) -> URL {
		cacheDirectory.appending(path: "official-endfield-\(key).webp")
	}

	private nonisolated func endfieldVideoURL(for key: String) -> URL {
		cacheDirectory.appending(path: "official-endfield-\(key).mp4")
	}

	private nonisolated func endfieldLogoCacheURL() -> URL {
		cacheDirectory.appending(path: "official-endfield-logo-global.png")
	}

	private nonisolated static func safeEndfieldCacheKey(_ value: String) -> String {
		String(
			value.prefix(256).filter {
				$0.isLetter || $0.isNumber || $0 == "-" || $0 == "_"
			}
		)
	}
}
