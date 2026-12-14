// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import CryptoKit
import Foundation

/// Applies incremental Endfield updates using `v2_verify_files`, passworded patch archives
/// (`cd_key`), and embedded `CHDiffPatch` (`hpatchz`), honoring `delete_files.txt` and
/// `vfs_files/vfs_patch/`.
///
/// Any preflight or patch-apply error leaves the caller able to fall back to `EndfieldInstaller`'s
/// full split-ZIP path. The API lists no hash per patch archive, so integrity rests on the
/// declared total size and the MD5 of every file in the verify manifest, which is itself checked
/// against `v2_verify_files_md5`.
package actor EndfieldPatcher {
	struct VerifyEntry: Sendable, Equatable {
		let path: String
		let md5: String
		let size: Int64?
	}

	private let chunkSession: HTTPChunkSession
	private let fetcher: CheckedHTTPFetcher
	private let server: EndfieldServer
	private let log: LauncherLog?

	package init(
		session: URLSession = .shared,
		server: EndfieldServer = .global,
		log: LauncherLog? = nil
	) {
		chunkSession = HTTPChunkSession(
			configuration: session.configuration,
			redirectValidator: DownloadHTTPPolicy.redirectValidator(for: server),
			maximumBufferedBytes: AppConstants.Network.maximumBufferedStreamBytes
		)
		fetcher = CheckedHTTPFetcher(
			loader: BoundedHTTPDataLoader(
				session: session,
				maximumBufferedBytes: AppConstants.Network.maximumBufferedStreamBytes
			)
		)
		self.server = server
		self.log = log
	}

	/// Downloads and applies `patch` under `gameDirectory` while holding its install lease.
	package func applyPatch(
		_ patch: EndfieldPatch,
		server: EndfieldServer? = nil,
		gameDirectory: URL,
		workingDirectory: URL
	) async throws {
		let targetServer = server ?? self.server
		guard !patch.urls.isEmpty else {
			throw EndfieldInstallError.patchFailed("patch has no archive URLs")
		}
		guard let verifyURL = patch.verifyURL else {
			throw EndfieldInstallError.patchFailed("patch has no verify manifest")
		}
		try await withInstallLease(at: gameDirectory) { lease in
			let stagingRoot = workingDirectory.appending(
				path: "patch-\(UUID().uuidString)", directoryHint: .isDirectory)
			try FileManager.default.createDirectory(
				at: stagingRoot, withIntermediateDirectories: true)
			defer {
				// best effort: remove app-owned patch staging directory
				try? FileManager.default.removeItem(at: stagingRoot)
			}

			let encrypted = try await self.downloadManifestBytes(
				from: verifyURL, server: targetServer, expectedMD5: patch.verifyMD5,
				expectedSize: patch.verifySize)
			let verifyEntries = try Self.parseVerifyManifest(
				try HypergryphManifestCipher.decrypt(encrypted))

			let archives = try await self.downloadArchives(
				patch, server: targetServer, into: stagingRoot)
			let extractedRoot = stagingRoot.appending(
				path: "extracted", directoryHint: .isDirectory)
			try await withInstallLease(at: extractedRoot) { extracted in
				for archiveURL in archives {
					let archive = try await Zip64StreamReader.openLocalArchive(at: archiveURL)
					try await Zip64StreamReader.extractAll(
						archive, into: extracted.directory, password: patch.cdKey, log: self.log)
				}
			}

			try await Self.applyExtractedPatchDirectory(
				patchRoot: extractedRoot,
				gameDirectory: lease.directory,
				verifyEntries: verifyEntries
			)
		}
	}

	/// Downloads every archive and checks their combined size against the declared total.
	private func downloadArchives(
		_ patch: EndfieldPatch,
		server: EndfieldServer,
		into stagingRoot: URL
	) async throws -> [URL] {
		let limit = patch.totalSize ?? AppConstants.Endfield.patchPayloadMaximumBytes
		var downloaded: Int64 = 0
		var archives: [URL] = []
		for (index, url) in patch.urls.enumerated() {
			try Task.checkCancellation()
			let archiveURL = stagingRoot.appending(path: "patch-\(index).zip")
			downloaded += try await chunkSession.downloadWholeFile(
				url, to: archiveURL, server: server, maximumBytes: limit - downloaded, log: log)
			archives.append(archiveURL)
		}
		if let total = patch.totalSize, downloaded != total {
			throw InstallerError.downloadedSizeMismatch(
				path: "patch", expected: total, actual: downloaded)
		}
		return archives
	}

	static func parseVerifyManifest(_ plain: Data) throws -> [VerifyEntry] {
		guard let text = String(data: plain, encoding: .utf8) else {
			throw EndfieldInstallError.patchFailed("verify manifest is not UTF-8")
		}
		let decoder = JSONDecoder()
		var entries: [VerifyEntry] = []
		for line in text.split(whereSeparator: \.isNewline) {
			let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
			guard !trimmed.isEmpty else { continue }
			let parsed: VerifyLine
			do {
				parsed = try decoder.decode(VerifyLine.self, from: Data(trimmed.utf8))
			} catch {
				throw EndfieldInstallError.patchFailed("malformed verify manifest line")
			}
			let md5 = parsed.md5.lowercased()
			guard ManifestChecksum.isMD5(md5), parsed.size.map({ $0 >= 0 }) ?? true else {
				throw EndfieldInstallError.patchFailed(
					"invalid verify manifest entry: \(parsed.path)")
			}
			entries.append(VerifyEntry(path: parsed.path, md5: md5, size: parsed.size))
		}
		return entries
	}

	private struct VerifyLine: Decodable {
		let path: String
		let md5: String
		let size: Int64?

		private enum Keys: String, CodingKey {
			case path, name, md5, size
			case fileSize = "file_size"
		}

		init(from decoder: any Decoder) throws {
			let container = try decoder.container(keyedBy: Keys.self)
			guard
				let path = try container.decodeIfPresent(String.self, forKey: .path)
					?? container.decodeIfPresent(String.self, forKey: .name)
			else {
				throw DecodingError.keyNotFound(
					Keys.path,
					.init(codingPath: decoder.codingPath, debugDescription: "no path or name"))
			}
			self.path = path
			md5 = try container.decode(String.self, forKey: .md5)
			size =
				try container.decodeIfPresent(Int64.self, forKey: .size)
				?? container.decodeIfPresent(Int64.self, forKey: .fileSize)
		}
	}

	private func downloadManifestBytes(
		from url: URL,
		server: EndfieldServer,
		expectedMD5: String?,
		expectedSize: Int64?
	) async throws -> Data {
		let result = try await fetcher.fetch(
			[URLRequest(url: url)],
			policy: HTTPFetchPolicy(
				maximumBytes: AppConstants.Endfield.patchManifestMaximumBytes,
				attemptsPerCandidate: AppConstants.Network.maxDownloadAttempts,
				backoffStep: AppConstants.Network.retryBackoffStep
			),
			redirectValidator: DownloadHTTPPolicy.redirectValidator(for: server)
		)
		if let expectedSize, Int64(result.data.count) != expectedSize {
			throw InstallerError.downloadedSizeMismatch(
				path: url.lastPathComponent,
				expected: expectedSize,
				actual: Int64(result.data.count))
		}
		if let expectedMD5 {
			let actual = Insecure.MD5.hash(data: result.data).hexString
			guard actual == expectedMD5 else {
				throw InstallerError.checksumMismatch(
					path: url.lastPathComponent, expected: expectedMD5, actual: actual)
			}
		}
		return result.data
	}
}
