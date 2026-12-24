// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

private struct IconFileIdentity: Sendable, Equatable {
	let deviceNumber: UInt64?
	let fileNumber: UInt64?
	let size: UInt64?
	let modificationDate: Date?
}

struct IconPublicationSnapshotError: LauncherDiagnosticError, SupportCodeProviding {
	let diagnosticDescription: String

	var errorDescription: String? {
		String(localized: "Icon files changed while an update was being prepared. Try again.")
	}

	var supportCode: SupportCode? { .appIconFailed }
}

struct IconRollbackFailure: LauncherDiagnosticError, SupportCodeProviding {
	let original: any Error
	let rollbackErrors: [any Error]

	var errorDescription: String? {
		String(
			localized: "The icon update failed, and the previous icons could not be fully restored."
		)
	}

	var supportCode: SupportCode? { .appIconFailed }

	var diagnosticDescription: String {
		let details = rollbackErrors.map(\.localizedDescription).joined(separator: "; ")
		return
			"Icon publication failed: \(original.localizedDescription). Rollback failures: \(details)"
	}
}

package enum CustomizationImageIO {
	struct PreparedPublication: Sendable {
		fileprivate let destinations: [URL]
		fileprivate let identities: [IconFileIdentity?]
		fileprivate let backupURLs: [URL?]

		func discard(log: LauncherLog) {
			CustomizationImageIO.cleanupBackups(backupURLs, preserving: [], log: log)
		}
	}

	@concurrent
	static func load(_ url: URL) async throws -> Data {
		try readValidatedArtwork(at: url)
	}

	@concurrent
	static func prepareArtwork(_ data: Data, source: URL) async throws -> String {
		try validate(data, source: source)
		let digest = SHA256.hash(data: data)
		return "custom.\(digest.map { String(format: "%02x", $0) }.joined())"
	}

	@concurrent
	static func validateOffMainActor(_ data: Data, source: URL) async throws {
		try validate(data, source: source)
	}

	// Decodes full-size artwork off the main actor; `NSImage(data:)` would defer the decode to
	// the first draw. The thumbnail API is used only to honor EXIF orientation.
	@concurrent
	package static func decodeImage(_ data: Data) async -> CGImage? {
		guard
			let source = CGImageSourceCreateWithData(data as CFData, nil),
			let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
				as? [CFString: Any],
			let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
			let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue
		else { return nil }
		let options: [CFString: Any] = [
			kCGImageSourceCreateThumbnailFromImageAlways: true,
			kCGImageSourceThumbnailMaxPixelSize: max(width, height),
			kCGImageSourceCreateThumbnailWithTransform: true,
			kCGImageSourceShouldCacheImmediately: true,
		]
		return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
	}

	private static func readValidatedArtwork(at url: URL) throws -> Data {
		let values = try url.resourceValues(forKeys: [
			.fileSizeKey, .totalFileAllocatedSizeKey, .isRegularFileKey,
		])
		guard values.isRegularFile == true else {
			throw CustomizationError.invalidCustomImage(url)
		}
		let allocatedSize = values.totalFileAllocatedSize ?? values.fileSize ?? 0
		guard
			allocatedSize > 0,
			allocatedSize <= AppConstants.Artwork.launcherMaximumBytes
		else { throw CustomizationError.invalidCustomImage(url) }
		let data = try Data(contentsOf: url, options: .mappedIfSafe)
		try validate(data, source: url)
		return data
	}

	@concurrent
	static func stage(_ data: Data, at url: URL) async throws {
		try FileManager.default.createDirectory(
			at: url.deletingLastPathComponent(),
			withIntermediateDirectories: true
		)
		try data.write(to: url, options: .atomic)
	}

	static func stagedURL(for destination: URL, operationID: UUID) -> URL {
		destination.appendingPathExtension("stage.\(operationID.uuidString)")
	}

	static func commit(_ stagedURL: URL, to destination: URL) throws {
		let fileManager = FileManager.default
		if fileManager.fileExists(atPath: destination.path) {
			_ = try fileManager.replaceItemAt(destination, withItemAt: stagedURL)
		} else {
			try fileManager.moveItem(at: stagedURL, to: destination)
		}
	}

	@concurrent
	static func preparePublication(
		_ destinations: [URL],
		operationID: UUID,
		log: LauncherLog
	) async throws -> PreparedPublication {
		let identities = try fileIdentities(for: destinations)
		var backupURLs = [URL?](repeating: nil, count: destinations.count)
		do {
			for (index, destination) in destinations.enumerated()
			where identities[index] != nil {
				let backupURL = destination.appendingPathExtension(
					"backup.\(operationID.uuidString).\(index)"
				)
				backupURLs[index] = backupURL
				try FileManager.default.copyItem(at: destination, to: backupURL)
			}
			// Reject a mixed backup set if another icon publication raced these copies.
			guard try fileIdentities(for: destinations) == identities else {
				throw IconPublicationSnapshotError(
					diagnosticDescription:
						"Icon files changed while backups were being prepared."
				)
			}
			return PreparedPublication(
				destinations: destinations,
				identities: identities,
				backupURLs: backupURLs
			)
		} catch {
			cleanupBackups(backupURLs, preserving: [], log: log)
			throw error
		}
	}

	static func publish(
		_ replacements: [(staged: URL, destination: URL)],
		prepared: PreparedPublication,
		using committer: CustomizationController.IconCommitter,
		log: LauncherLog
	) throws {
		do {
			guard replacements.map(\.destination) == prepared.destinations,
				try fileIdentities(for: prepared.destinations) == prepared.identities
			else {
				throw IconPublicationSnapshotError(
					diagnosticDescription:
						"Icon files changed before the prepared update could commit."
				)
			}
		} catch {
			prepared.discard(log: log)
			throw error
		}

		var attempted: [Int] = []
		do {
			for index in replacements.indices {
				attempted.append(index)
				try committer(replacements[index].staged, replacements[index].destination)
			}
		} catch {
			let original = error
			var rollbackFailures: [(index: Int, error: any Error)] = []
			for index in attempted.reversed() {
				do {
					if let backupURL = prepared.backupURLs[index] {
						try commit(backupURL, to: prepared.destinations[index])
					} else {
						try removeIfPresent(prepared.destinations[index])
					}
				} catch {
					rollbackFailures.append((index, error))
				}
			}
			let failedIndexes = Set(rollbackFailures.map(\.index))
			cleanupBackups(prepared.backupURLs, preserving: failedIndexes, log: log)
			guard !rollbackFailures.isEmpty else { throw original }
			throw IconRollbackFailure(
				original: original,
				rollbackErrors: rollbackFailures.map(\.error)
			)
		}
		cleanupBackups(prepared.backupURLs, preserving: [], log: log)
	}

	private static func fileIdentities(for urls: [URL]) throws -> [IconFileIdentity?] {
		try urls.map { url in
			let attributes: [FileAttributeKey: Any]
			do {
				attributes = try FileManager.default.attributesOfItem(atPath: url.path)
			} catch {
				if (error as? CocoaError)?.code == .fileReadNoSuchFile
					|| (error as? POSIXError)?.code == .ENOENT
				{
					return nil
				}
				throw error
			}
			guard attributes[.type] as? FileAttributeType == .typeRegular else {
				throw IconPublicationSnapshotError(
					diagnosticDescription: "Icon destination is not a regular file: \(url.path)"
				)
			}
			return IconFileIdentity(
				deviceNumber: (attributes[.systemNumber] as? NSNumber)?.uint64Value,
				fileNumber: (attributes[.systemFileNumber] as? NSNumber)?.uint64Value,
				size: (attributes[.size] as? NSNumber)?.uint64Value,
				modificationDate: attributes[.modificationDate] as? Date
			)
		}
	}

	private static func cleanupBackups(
		_ backupURLs: [URL?],
		preserving indexes: Set<Int>,
		log: LauncherLog
	) {
		for (index, backupURL) in backupURLs.enumerated()
		where !indexes.contains(index) {
			if let backupURL { discard(backupURL, log: log) }
		}
	}

	static func discard(_ url: URL, log: LauncherLog) {
		guard FileManager.default.fileExists(atPath: url.path) else { return }
		log.attempt(.customization, "remove-temporary-icon") {
			try FileManager.default.removeItem(at: url)
		}
	}

	static func removeIfPresent(_ url: URL) throws {
		if FileManager.default.fileExists(atPath: url.path) {
			try FileManager.default.removeItem(at: url)
		}
	}

	@concurrent
	static func encodePNGs(of pair: RenderedIconPair) async throws -> (launcher: Data, game: Data) {
		(try pngData(of: pair.launcher), try pngData(of: pair.game))
	}

	@concurrent
	static func encodePNG(of icon: RenderedIcon) async throws -> Data {
		try pngData(of: icon.image)
	}

	private static func pngData(of image: NSImage) throws -> Data {
		guard
			let tiff = image.tiffRepresentation,
			let source = CGImageSourceCreateWithData(tiff as CFData, nil),
			let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
		else { throw CustomizationError.cannotEncodeAppIcon }
		let output = NSMutableData()
		guard
			let destination = CGImageDestinationCreateWithData(
				output,
				UTType.png.identifier as CFString,
				1,
				nil
			)
		else { throw CustomizationError.cannotEncodeAppIcon }
		CGImageDestinationAddImage(destination, image, nil)
		guard CGImageDestinationFinalize(destination) else {
			throw CustomizationError.cannotEncodeAppIcon
		}
		return output as Data
	}

	static func validate(_ data: Data, source: URL) throws {
		guard
			!data.isEmpty,
			data.count <= AppConstants.Artwork.launcherMaximumBytes,
			let imageSource = CGImageSourceCreateWithData(data as CFData, nil),
			CGImageSourceGetCount(imageSource) == 1,
			let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil)
				as? [CFString: Any],
			let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
			let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
			dimensionsAreSafe(width: width, height: height)
		else { throw CustomizationError.invalidCustomImage(source) }
	}

	static func dimensionsAreSafe(width: Int, height: Int) -> Bool {
		width > 0 && height > 0
			&& width <= AppConstants.Artwork.maximumDimension
			&& height <= AppConstants.Artwork.maximumDimension
			&& width <= AppConstants.Artwork.maximumPixels / height
	}
}
