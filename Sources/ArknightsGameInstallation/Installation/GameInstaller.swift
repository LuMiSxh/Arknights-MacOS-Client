// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Darwin
import Foundation

/// Installs or repairs a region from its manifest, resuming partial downloads and reusing
/// unchanged files by checksum.
package struct GameInstaller: Sendable {
	package typealias ProgressHandler = @Sendable (DownloadProgress) async -> Void

	let api: any LauncherAPIProviding
	let chunkSession: HTTPChunkSession
	let compatibilityManager: GameCompatibilityManager
	let concurrentDownloads = AppConstants.Network.concurrentDownloads
	let log: LauncherLog?
	let clock: any Clock<Duration>
	let availableCapacity: @Sendable (URL) throws -> Int64
	// Directories of other regions' installations, resolved per operation so custom
	// install locations are honored. `nil` disables cross-region reuse.
	let reuseSourceDirectories: (@Sendable (GameRegion) async -> [URL])?

	package init(
		api: any LauncherAPIProviding,
		session: URLSession = .shared,
		compatibilityManager: GameCompatibilityManager,
		log: LauncherLog? = nil,
		clock: any Clock<Duration> = ContinuousClock(),
		availableCapacity: @escaping @Sendable (URL) throws -> Int64 = {
			try GameInstaller.availableCapacityBytes(at: $0)
		},
		reuseSourceDirectories: (@Sendable (GameRegion) async -> [URL])? = nil
	) {
		self.availableCapacity = availableCapacity
		self.api = api
		chunkSession = HTTPChunkSession(
			configuration: session.configuration,
			maximumBufferedBytes: AppConstants.Network.maximumBufferedStreamBytes
		)
		self.compatibilityManager = compatibilityManager
		self.log = log
		self.clock = clock
		self.reuseSourceDirectories = reuseSourceDirectories
	}

	// Every failure leaves the `.part` file either resumable or truncated to
	// match the progress that was rolled back.
	func download(
		_ item: ManifestFile,
		source: String,
		baseURL: URL,
		installDirectory: InstallerDirectory,
		counter: ProgressCounter,
		progress: @escaping ProgressHandler,
		region: GameRegion = .global
	) async throws -> Int64 {
		try Task.checkCancellation()
		let download = try openPartialDownload(
			item,
			installDirectory: installDirectory,
			counter: counter,
			progress: progress
		)
		defer { download.closeAfterFailure(log: log) }
		try await reconcileResumeState(of: download)

		if download.existingBytes == item.byteCount {
			try Task.checkCancellation()
			try await promote(download, networkBytes: 0)
			return 0
		}

		let request = try resumeRequest(
			for: download,
			source: source,
			baseURL: baseURL,
			region: region
		)
		try download.handle.seekToEnd()
		let networkBytes = try await receive(
			request,
			redirectValidator: DownloadHTTPPolicy.redirectValidator(for: region),
			into: download
		)
		try download.handle.synchronize()
		try Task.checkCancellation()
		try await promote(download, networkBytes: networkBytes)
		return networkBytes
	}

	private func promote(_ download: PartialDownload, networkBytes: Int64) async throws {
		try await finishDownload(
			download.item,
			partial: download.partial,
			partialDescriptor: download.descriptor,
			destination: download.destination,
			metadataFile: download.metadataFile,
			countedBytes: download.existingBytes + networkBytes,
			counter: download.counter,
			progress: download.progress
		)
		try download.close()
		if let update = await download.counter.add(bytes: 0, force: true) {
			await download.progress(update)
		}
	}
}
