// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation

extension HTTPChunkSession {
	/// Downloads `url` in one piece into a fresh file at `destination` and returns its size.
	/// Accepts only a 200 response and stops once the body exceeds `maximumBytes`.
	func downloadWholeFile(
		_ url: URL,
		to destination: URL,
		server: EndfieldServer,
		maximumBytes: Int64,
		log: LauncherLog?
	) async throws -> Int64 {
		try await withPartialFile(at: destination, log: log) { handle, _ in
			try handle.truncate(atOffset: 0)
			var written: Int64 = 0
			let stream = self.stream(
				for: URLRequest(url: url),
				redirectValidator: DownloadHTTPPolicy.redirectValidator(for: server)
			)
			for try await event in stream.events {
				switch event {
				case .response(let response):
					guard response.statusCode == 200 else {
						throw InstallerError.invalidDownloadResponse(
							status: response.statusCode, path: url.lastPathComponent)
					}
				case .data(let chunk):
					written += Int64(chunk.count)
					guard written <= maximumBytes else {
						throw InstallerError.downloadedSizeMismatch(
							path: url.lastPathComponent, expected: maximumBytes, actual: written)
					}
					try handle.write(contentsOf: chunk)
					stream.acknowledge(chunk.count)
				}
			}
			return written
		}
	}
}
