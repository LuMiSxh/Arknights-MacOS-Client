// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation
import OSLog

struct ReceivedTransfer {
	var newlyDownloaded: Int64 = 0
	var receivedResponse = false
	var responseBodyBytes: Int64 = 0

	var rangeBaseBytes: Int64
	var expectedRangeBytes: Int64?
}

// Streams a file response into its partial, keeping the partial and the progress counter
// consistent on every failure.
extension GameInstaller {
	func receive(
		_ request: URLRequest,
		redirectValidator: @escaping @Sendable (URL) -> Bool,
		into download: PartialDownload
	) async throws -> Int64 {
		let item = download.item
		let signpostID = InstallerSignposts.signposter.makeSignpostID()
		let receiveInterval = InstallerSignposts.signposter.beginInterval(
			"Receive", id: signpostID, "\(item.path)")
		defer { InstallerSignposts.signposter.endInterval("Receive", receiveInterval) }
		var firstByteInterval: OSSignpostIntervalState? =
			InstallerSignposts.signposter.beginInterval(
				"First byte", id: signpostID, "\(item.path)")
		defer {
			if let interval = firstByteInterval {
				InstallerSignposts.signposter.endInterval("First byte", interval)
			}
		}
		let stream = chunkSession.stream(for: request, redirectValidator: redirectValidator)
		defer { stream.cancel() }
		var transfer = ReceivedTransfer(rangeBaseBytes: download.existingBytes)
		do {
			try await withTaskCancellationHandler(
				operation: {
					for try await event in stream.events {
						try Task.checkCancellation()
						switch event {
						case .response(let response):
							try await acceptResponse(response, for: download, transfer: &transfer)
						case .data(let data):
							if let interval = firstByteInterval {
								InstallerSignposts.signposter.endInterval("First byte", interval)
								firstByteInterval = nil
							}
							try await write(data, from: stream, to: download, transfer: &transfer)
						}
					}
				},
				onCancel: {
					stream.cancel()
				})
		} catch {
			let resolved = HTTPCancellation.resolve(error)
			if let transportError = resolved as? HTTPTransportError {
				throw Self.launcherError(for: transportError)
			}
			throw resolved
		}
		// A cancelled stream ends like a complete one. Its short body must not be rolled back.
		try Task.checkCancellation()
		try await validateCompletedTransfer(transfer, for: download)
		return transfer.newlyDownloaded
	}

	private func acceptResponse(
		_ response: HTTPURLResponse,
		for download: PartialDownload,
		transfer: inout ReceivedTransfer
	) async throws {
		let item = download.item
		let classification = HTTPRangeResponse.classify(
			response, requestedOffset: download.existingBytes)
		if case .unexpectedStatus(let status) = classification {
			throw InstallerError.invalidDownloadResponse(status: status, path: item.path)
		}
		let responseMetadata = try Self.resumeMetadata(from: response, manifestHash: item.hash)
		switch classification {
		case .resume(let contentRange, let byteCount):
			try await acceptRangeResponse(
				contentRange,
				byteCount: byteCount,
				metadata: responseMetadata,
				for: download,
				transfer: &transfer
			)
		case .invalidRange, .unexpectedStatus:
			throw LauncherError.invalidResponse
		case .restartFromZero:
			guard
				response.expectedContentLength < 0
					|| response.expectedContentLength == item.byteCount
			else { throw LauncherError.invalidResponse }
			if download.existingBytes > 0 {
				// The server ignored the range, so the whole file restarts from zero.
				try await download.discardBytes(.restart(counted: download.existingBytes))
				download.existingBytes = 0
			}
			transfer.rangeBaseBytes = 0
			try writeResumeMetadata(responseMetadata, to: download.metadataFile)
			download.resumeMetadata = responseMetadata
		}
		transfer.receivedResponse = true
	}

	private func acceptRangeResponse(
		_ contentRange: HTTPContentRange,
		byteCount: Int64,
		metadata responseMetadata: InstallerResumeMetadata,
		for download: PartialDownload,
		transfer: inout ReceivedTransfer
	) async throws {
		let item = download.item
		guard contentRange.total == item.byteCount else { throw LauncherError.invalidResponse }
		var acceptedMetadata = responseMetadata
		if let priorMetadata = download.resumeMetadata,
			ManifestChecksum.matches(priorMetadata.manifestHash, expected: item.hash)
		{
			if !priorMetadata.matchesEntity(responseMetadata) {
				try await download.discardBytes(.restart(counted: download.existingBytes))
				download.existingBytes = 0
				try download.metadataFile.unlink()
				download.resumeMetadata = nil
				throw LauncherError.invalidResponse
			}
			acceptedMetadata = priorMetadata.preservingValidatorsOmitted(by: responseMetadata)
		}
		transfer.rangeBaseBytes = download.existingBytes
		transfer.expectedRangeBytes = byteCount
		try writeResumeMetadata(acceptedMetadata, to: download.metadataFile)
		download.resumeMetadata = acceptedMetadata
	}

	private func write(
		_ data: Data,
		from stream: HTTPChunkStream,
		to download: PartialDownload,
		transfer: inout ReceivedTransfer
	) async throws {
		let item = download.item
		guard transfer.receivedResponse else { throw LauncherError.invalidResponse }
		let accumulatedBytes = download.existingBytes + transfer.newlyDownloaded
		let incomingBytes = Int64(data.count)
		do throws(ByteLimitExceeded) {
			_ = try BoundedByteCount.adding(
				incomingBytes, to: accumulatedBytes, limit: item.byteCount)
		} catch {
			try await download.discardBytes(
				.overflow(counted: accumulatedBytes))
			throw InstallerError.downloadedSizeMismatch(
				path: item.path,
				expected: item.byteCount,
				actual: error.attempted
			)
		}
		let newResponseBodyBytes: Int64
		do {
			newResponseBodyBytes = try BoundedByteCount.adding(
				incomingBytes,
				to: transfer.responseBodyBytes,
				limit: transfer.expectedRangeBytes ?? .max
			)
		} catch {
			try await discardRange(of: download, transfer: transfer)
			throw LauncherError.invalidResponse
		}
		try download.handle.write(contentsOf: data)
		stream.acknowledge(data.count)
		transfer.newlyDownloaded += incomingBytes
		transfer.responseBodyBytes = newResponseBodyBytes
		if let update = await download.counter.add(bytes: incomingBytes) {
			await download.progress(update)
		}
	}

	private func validateCompletedTransfer(
		_ transfer: ReceivedTransfer,
		for download: PartialDownload
	) async throws {
		guard transfer.receivedResponse else { throw LauncherError.invalidResponse }
		if let expectedRangeBytes = transfer.expectedRangeBytes,
			transfer.responseBodyBytes != expectedRangeBytes
		{
			try await discardRange(of: download, transfer: transfer, synchronizes: true)
			throw LauncherError.invalidResponse
		}
	}

	// Keeps the bytes that existed before the range response and discards what it added.
	private func discardRange(
		of download: PartialDownload,
		transfer: ReceivedTransfer,
		synchronizes: Bool = false
	) async throws {
		try await download.discardBytes(
			.receivedRange(
				truncatingTo: UInt64(transfer.rangeBaseBytes),
				counted: transfer.newlyDownloaded,
				synchronizes: synchronizes))
	}
}
