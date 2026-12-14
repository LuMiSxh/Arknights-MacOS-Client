// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

package struct EndfieldPart: Sendable, Equatable, Codable {
	package let name: String
	package let url: URL
	package let md5: String
	package let size: Int64

	package init(name: String, url: URL, md5: String, size: Int64) {
		self.name = name
		self.url = url
		self.md5 = md5
		self.size = size
	}
}

/// What identifies a split archive on disk. Cached plans and install state are valid only while
/// it matches the manifest.
struct EndfieldPartSignature: Codable, Equatable {
	let name: String
	let md5: String
	let size: Int64
}

package struct EndfieldManifest: Sendable, Equatable {
	package let version: String
	package let parts: [EndfieldPart]
	package let installedSize: Int64

	/// The sum of part sizes, or `nil` when it overflows `Int64`.
	static func checkedDownloadSize(of parts: [EndfieldPart]) -> Int64? {
		var total: Int64 = 0
		for part in parts {
			let (sum, overflow) = total.addingReportingOverflow(part.size)
			if overflow { return nil }
			total = sum
		}
		return total
	}

	package var downloadSize: Int64 {
		Self.checkedDownloadSize(of: parts) ?? .max
	}

	var signature: [EndfieldPartSignature] {
		parts.map { EndfieldPartSignature(name: $0.name, md5: $0.md5, size: $0.size) }
	}

	/// Saturates instead of overflowing, so a hostile manifest reads as "too large".
	package func estimatedPeakDiskBytes(remainingInstalledBytes: Int64? = nil) -> Int64 {
		let largest = parts.map(\.size).max() ?? 0
		let (held, heldOverflow) = largest.multipliedReportingOverflow(
			by: Int64(AppConstants.Endfield.peakPartsOnDisk))
		let (total, totalOverflow) = (remainingInstalledBytes ?? installedSize)
			.addingReportingOverflow(held)
		return heldOverflow || totalOverflow ? .max : total
	}
}

package struct EndfieldPatch: Sendable, Equatable {
	package let urls: [URL]
	package let verifyURL: URL?
	package let verifyMD5: String?
	package let verifySize: Int64?
	package let cdKey: String?
	/// The declared size of all archives together. The API lists no per-archive hash.
	package let totalSize: Int64?
}

package struct EndfieldLatestResponse: Sendable, Equatable {
	package let version: String
	package let manifest: EndfieldManifest?
	package let patch: EndfieldPatch?
}

package struct EndfieldInstalledGame: Sendable, Equatable {
	package let version: String
}

package struct GryphlinkLauncherRelease: Sendable, Equatable {
	package let version: String
	package let url: URL
	package let md5: String
	package let size: Int64
}
