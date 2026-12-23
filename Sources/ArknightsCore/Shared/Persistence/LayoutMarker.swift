// SPDX-License-Identifier: MPL-2.0

import Darwin
import Foundation

enum LayoutMarkerError: Error, Equatable, Sendable, CustomStringConvertible {
	case unsafeNode(URL)
	case cannotInspect(URL, reason: String)
	case invalidLayout(URL, String)
	case unsupportedSchema(URL, Int)
	case cannotWriteLayout(URL, String)
	case cannotCreateDirectory(URL, String)

	var description: String {
		switch self {
		case .unsafeNode(let url):
			"Unsafe non-file or symbolic-link node: \(url.path)"
		case .cannotInspect(let url, let reason):
			"Could not inspect storage node \(url.path): \(reason)"
		case .invalidLayout(let url, let reason):
			"Could not read the layout file \(url.path): \(reason)"
		case .unsupportedSchema(let url, let version):
			"The layout file \(url.path) uses unsupported schema version \(version)"
		case .cannotWriteLayout(let url, let reason):
			"Could not write the layout file \(url.path): \(reason)"
		case .cannotCreateDirectory(let url, let reason):
			"Could not create the directory \(url.path): \(reason)"
		}
	}
}

/// Guards the Application Support layout: `layout.json` records the schema version, and a
/// newer version than this build understands stops startup instead of risking the data.
package enum LayoutMarker {
	// Layout files written by 1.0.x also carry a `leftoversCleaned` flag; decoding ignores it.
	private struct Document: Codable {
		let schemaVersion: Int
	}

	/// Creates `Artwork/` and stamps a missing `layout.json`. Throws on an unreadable marker, a
	/// future schema version, or a node of the wrong kind.
	package static func ensure(paths: AppPaths, fileManager: FileManager = .default) throws {
		if try readSchemaVersion(at: paths.layoutFile) == nil {
			try write(paths: paths, fileManager: fileManager)
		}
		try ensureArtworkDirectory(paths: paths, fileManager: fileManager)
	}

	private static func readSchemaVersion(at url: URL) throws -> Int? {
		switch try nodeState(at: url) {
		case .absent:
			return nil
		case .directory:
			throw LayoutMarkerError.unsafeNode(url)
		case .file:
			let document: Document
			do {
				document = try JSONDecoder().decode(Document.self, from: Data(contentsOf: url))
			} catch {
				throw LayoutMarkerError.invalidLayout(url, error.localizedDescription)
			}
			guard document.schemaVersion == AppConstants.Storage.layoutSchemaVersion else {
				throw LayoutMarkerError.unsupportedSchema(url, document.schemaVersion)
			}
			return document.schemaVersion
		}
	}

	private static func write(paths: AppPaths, fileManager: FileManager) throws {
		do {
			let data = try JSONEncoder().encode(
				Document(schemaVersion: AppConstants.Storage.layoutSchemaVersion))
			try fileManager.createDirectory(
				at: paths.applicationSupportRoot, withIntermediateDirectories: true)
			try data.write(to: paths.layoutFile, options: .atomic)
		} catch {
			throw LayoutMarkerError.cannotWriteLayout(
				paths.layoutFile, error.localizedDescription)
		}
	}

	// Customized artwork, icons, and the logo source live in `Artwork`, so the folder exists on
	// every start and customization only has to write its files.
	private static func ensureArtworkDirectory(paths: AppPaths, fileManager: FileManager) throws {
		let url = paths.artworkDirectory
		switch try nodeState(at: url) {
		case .absent:
			do {
				try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
			} catch {
				throw LayoutMarkerError.cannotCreateDirectory(url, error.localizedDescription)
			}
		case .directory:
			break
		case .file:
			throw LayoutMarkerError.unsafeNode(url)
		}
	}

	private enum NodeState {
		case absent
		case directory
		case file
	}

	// `lstat` so a symbolic link is never followed; links and special nodes are unsafe.
	private static func nodeState(at url: URL) throws -> NodeState {
		var status = stat()
		let result = url.withUnsafeFileSystemRepresentation { representation -> Int32 in
			guard let representation else { return -1 }
			return lstat(representation, &status)
		}
		guard result == 0 else {
			let error = errno
			if error == ENOENT { return .absent }
			throw LayoutMarkerError.cannotInspect(url, reason: "errno \(error)")
		}
		switch status.st_mode & S_IFMT {
		case S_IFDIR: return .directory
		case S_IFREG: return .file
		default: throw LayoutMarkerError.unsafeNode(url)
		}
	}
}
