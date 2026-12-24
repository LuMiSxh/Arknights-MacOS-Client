// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation
import Synchronization

struct WallpaperTagManifest: Decodable, Sendable {
	let schemaVersion: Int
	let tags: [String: [String]]
}

// Holds the current wallpaper tags: the bundled manifest as the offline baseline, plus the
// repository's current manifest once the gallery downloads it, so tags for new wallpapers reach
// players without a launcher release.
package final class WallpaperTagStore: Sendable {
	static let shared = {
		do {
			return WallpaperTagStore(bundled: try WallpaperTagCatalog.loadBundled())
		} catch {
			return WallpaperTagStore(bundled: [:], loadFailure: error)
		}
	}()

	/// Why the bundled manifest is missing; the gallery service logs it.
	let loadFailure: (any Error)?
	private let bundled: [String: [String]]
	private let storage: Mutex<[String: [String]]>

	init(bundled: [String: [String]], loadFailure: (any Error)? = nil) {
		self.loadFailure = loadFailure
		self.bundled = bundled
		storage = Mutex(bundled)
	}

	package var tags: [String: [String]] { storage.withLock { $0 } }

	// Adds a downloaded manifest's tags; its entries replace bundled entries with the same ID.
	func apply(_ downloaded: [String: [String]]) {
		let merged = bundled.merging(downloaded) { _, new in new }
		storage.withLock { $0 = merged }
	}

	// Drops downloaded tags, for example after the gallery cache was cleared.
	func resetToBundled() {
		storage.withLock { $0 = bundled }
	}
}

package enum WallpaperTagCatalog {
	static let supportedSchemaVersion = 1

	package static var shared: [String: [String]] { WallpaperTagStore.shared.tags }

	package static func tags(for wallpaperID: String) -> [String] {
		let tags = shared
		if let match = tags[wallpaperID] { return match }
		guard wallpaperID.hasPrefix("wp_") else { return [] }
		return tags["global-" + String(wallpaperID.dropFirst(3))] ?? []
	}

	static func decode(_ data: Data) throws -> [String: [String]] {
		let manifest = try JSONDecoder().decode(WallpaperTagManifest.self, from: data)
		guard manifest.schemaVersion == supportedSchemaVersion else {
			throw DecodingError.dataCorrupted(
				DecodingError.Context(
					codingPath: [],
					debugDescription: "Unsupported wallpaper tag schema \(manifest.schemaVersion)"
				)
			)
		}
		return manifest.tags
	}

	fileprivate static func loadBundled() throws -> [String: [String]] {
		try decode(BundledResource.wallpaperTags.data())
	}
}
