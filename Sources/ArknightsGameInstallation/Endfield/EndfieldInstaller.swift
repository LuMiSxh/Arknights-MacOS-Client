// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation

/// Streaming split-ZIP installer for Arknights: Endfield.
///
/// Downloads parts sequentially with HTTP Range resume and MD5 verification, extracts every entry
/// whose spanning parts are present, and deletes each part once no unextracted entry overlaps it.
/// The extension files hold extraction, part download, and state persistence.
package actor EndfieldInstaller {
	package struct Progress: Sendable, Equatable {
		package let completedParts: Int
		package let totalParts: Int
		package let downloadedBytes: Int64
		package let totalDownloadBytes: Int64
		package let extractedEntries: Int
		package let totalEntries: Int
	}

	let chunkSession: HTTPChunkSession
	let fetcher: CheckedHTTPFetcher
	let server: EndfieldServer
	let log: LauncherLog?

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

	package func install(
		manifest: EndfieldManifest,
		server: EndfieldServer? = nil,
		gameDirectory: URL,
		downloadsDirectory: URL,
		planFile: URL,
		stateFile: URL,
		onProgress: (@Sendable (Progress) -> Void)? = nil
	) async throws {
		let targetServer = server ?? self.server
		try await withInstallLease(at: gameDirectory) { lease in
			let root = lease.directory
			let directory = try await self.resolveCentralDirectory(
				manifest: manifest, server: targetServer, planFile: planFile)
			let state = self.loadState(from: stateFile, matching: manifest.signature)
			let remainingBytes = try Self.remainingInstalledBytes(
				of: directory.entries, extracted: state.extracted)
			let requiredBytes = manifest.estimatedPeakDiskBytes(
				remainingInstalledBytes: remainingBytes)
			try Self.checkFreeDiskSpace(at: gameDirectory, requiredBytes: requiredBytes)

			try FileManager.default.createDirectory(
				at: downloadsDirectory, withIntermediateDirectories: true)
			try await self.runExtraction(
				manifest: manifest,
				directory: directory,
				gameDirectory: root,
				downloadsDirectory: downloadsDirectory,
				stateFile: stateFile,
				providePart: { part, targetDir, bytesCallback in
					try await self.downloadPart(
						part, server: targetServer, to: targetDir, onBytesWritten: bytesCallback)
				},
				onProgress: onProgress
			)
		}
	}

	private func resolveCentralDirectory(
		manifest: EndfieldManifest,
		server: EndfieldServer,
		planFile: URL
	) async throws -> Zip64StreamReader.CentralDirectory {
		let signature = manifest.signature
		if let cached = loadPlan(from: planFile, matching: signature) { return cached }

		let layout = try SplitLayout(sizes: manifest.parts.map(\.size))
		let urls = manifest.parts.map(\.url)
		let fetcher = self.fetcher
		let directory = try await Zip64StreamReader.readCentralDirectory(
			totalSize: manifest.downloadSize
		) { start, end in
			var result = Data()
			result.reserveCapacity(Int(end - start))
			var cursor = UInt64(start)
			let target = UInt64(end)
			while cursor < target {
				let index = try layout.partIndex(containing: cursor)
				let stop = min(target, layout.offsets[index + 1])
				let first = cursor - layout.offsets[index]
				let last = stop - layout.offsets[index] - 1
				var request = URLRequest(url: urls[index])
				request.setValue("bytes=\(first)-\(last)", forHTTPHeaderField: "Range")
				let fetched = try await fetcher.fetch(
					[request],
					policy: HTTPFetchPolicy(
						maximumBytes: Int(last - first + 1),
						acceptedStatusCodes: [206],
						attemptsPerCandidate: AppConstants.Network.maxDownloadAttempts,
						backoffStep: AppConstants.Network.retryBackoffStep
					),
					redirectValidator: DownloadHTTPPolicy.redirectValidator(for: server)
				)
				result.append(fetched.data)
				cursor = stop
			}
			return result
		}
		for entry in directory.entries {
			_ = try Zip64StreamReader.checkEntry(entry)
		}
		try Self.writeJSON(CachedPlan(parts: signature, directory: directory), to: planFile)
		return directory
	}

	static func remainingInstalledBytes(
		of entries: [Zip64StreamReader.Entry],
		extracted: Set<Int>
	) throws -> Int64 {
		var total: Int64 = 0
		for (index, entry) in entries.enumerated() where !extracted.contains(index) {
			let (sum, overflow) = total.addingReportingOverflow(
				Int64(exactly: entry.size) ?? .max)
			guard !overflow else {
				throw EndfieldInstallError.invalidArchive("entry sizes overflow")
			}
			total = sum
		}
		return total
	}
}
