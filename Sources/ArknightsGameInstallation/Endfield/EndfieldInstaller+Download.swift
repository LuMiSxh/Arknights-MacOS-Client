// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation

extension EndfieldInstaller {
	/// Makes `part` available as `directory/<name>`: reuses an intact file, otherwise downloads
	/// with `.part` resume and retries.
	func downloadPart(
		_ part: EndfieldPart,
		server: EndfieldServer,
		to directory: URL,
		onBytesWritten: @Sendable (Int64) -> Void
	) async throws {
		let finalURL = directory.appending(path: part.name)
		let partialURL = directory.appending(path: "\(part.name).part")
		if try await isIntact(part, at: finalURL) {
			onBytesWritten(part.size)
			return
		}

		for attempt in 1...AppConstants.Network.maxDownloadAttempts {
			do {
				try await downloadPartOnce(
					part, server: server, partialURL: partialURL, finalURL: finalURL,
					onBytesWritten: onBytesWritten
				)
				return
			} catch {
				if Task.isCancelled || error is CancellationError { throw CancellationError() }
				if attempt == AppConstants.Network.maxDownloadAttempts { throw error }
				let delay = AppConstants.Network.retryBackoffStep * attempt
				try await Task.sleep(for: delay, tolerance: delay / 5)
			}
		}
	}

	private func isIntact(_ part: EndfieldPart, at url: URL) async throws -> Bool {
		guard FileManager.default.fileExists(atPath: url.path) else { return false }
		do {
			let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
			guard (attributes[.size] as? NSNumber)?.int64Value == part.size else { return false }
			let actual = try await ManifestChecksum.md5(ofFileAt: url, expected: part.md5)
			return ManifestChecksum.matches(actual, expected: part.md5)
		} catch is CancellationError {
			throw CancellationError()
		} catch {
			log?.warning(
				.install, "endfield-cached-part-unreadable", ["part": part.name], error: error)
			return false
		}
	}

	private func downloadPartOnce(
		_ part: EndfieldPart,
		server: EndfieldServer,
		partialURL: URL,
		finalURL: URL,
		onBytesWritten: @Sendable (Int64) -> Void
	) async throws {
		let have = try await withPartialFile(at: partialURL, log: log) { handle, existing in
			var have = existing
			if have > part.size {
				try handle.truncate(atOffset: 0)
				have = 0
			}
			guard have < part.size else { return have }
			var request = URLRequest(url: part.url)
			if have > 0 {
				request.setValue("bytes=\(have)-", forHTTPHeaderField: "Range")
			}
			let stream = chunkSession.stream(
				for: request,
				redirectValidator: DownloadHTTPPolicy.redirectValidator(for: server)
			)
			for try await event in stream.events {
				switch event {
				case .response(let response):
					if response.statusCode == 206 && have > 0 {
						try handle.seekToEnd()
					} else if response.statusCode == 200 {
						try handle.truncate(atOffset: 0)
						have = 0
					} else {
						if response.statusCode == 416 { try handle.truncate(atOffset: 0) }
						throw InstallerError.invalidDownloadResponse(
							status: response.statusCode, path: part.name)
					}
				case .data(let chunk):
					have += Int64(chunk.count)
					guard have <= part.size else {
						throw InstallerError.downloadedSizeMismatch(
							path: part.name, expected: part.size, actual: have)
					}
					try handle.write(contentsOf: chunk)
					stream.acknowledge(chunk.count)
					onBytesWritten(have)
				}
			}
			return have
		}

		guard have == part.size else {
			// best effort: discard mismatched partial download
			try? FileManager.default.removeItem(at: partialURL)
			throw InstallerError.downloadedSizeMismatch(
				path: part.name, expected: part.size, actual: have)
		}
		let actualMD5 = try await ManifestChecksum.md5(ofFileAt: partialURL, expected: part.md5)
		guard ManifestChecksum.matches(actualMD5, expected: part.md5) else {
			// best effort: discard corrupt partial download
			try? FileManager.default.removeItem(at: partialURL)
			throw InstallerError.checksumMismatch(
				path: part.name, expected: part.md5, actual: actualMD5)
		}
		guard rename(partialURL.path, finalURL.path) == 0 else {
			throw POSIXError(.init(rawValue: errno) ?? .EIO)
		}
	}
}
