// SPDX-License-Identifier: MPL-2.0

import Foundation

package enum DownloadProgressFormatting {
	private static var byteCountStyle: ByteCountFormatStyle {
		ByteCountFormatStyle(
			style: .file,
			allowedUnits: .all,
			includesActualByteCount: false
		).locale(Locale(identifier: "en_US_POSIX"))
	}

	package static func byteCount(_ bytes: Int64) -> String {
		max(0, bytes).formatted(byteCountStyle)
	}

	package static func byteCount(_ bytes: UInt64) -> String {
		byteCount(bytes > UInt64(Int64.max) ? Int64.max : Int64(bytes))
	}

	package static func byteRate(_ bytesPerSecond: Double) -> String {
		let rounded = min(Double(Int64.max), max(0, bytesPerSecond)).rounded()
		let bytes = Int64(rounded)
		return bytes.formatted(byteCountStyle) + "/s"
	}

	package static func transferSummary(downloadedBytes: Int64, totalBytes: Int64) -> String {
		let downloaded = byteCount(downloadedBytes)
		let total = byteCount(totalBytes)
		return String(
			localized: "\(downloaded) of \(total)",
			comment:
				"Download progress bytes: %1$@ is downloaded size, %2$@ is total size (e.g. '1.2 GB of 8.5 GB')."
		)
	}

	/// The time left at the current rate, rounded so the label does not flicker on every tick:
	/// to 5 seconds under a minute and to whole minutes beyond. The rate is already smoothed by
	/// `TransferRateEstimator`, so the estimate follows sustained changes, not single chunks.
	/// Returns `nil` when nothing remains or the rate is unknown, which includes a stalled stream.
	package static func remainingTime(remainingBytes: Int64, bytesPerSecond: Double?) -> Duration? {
		guard remainingBytes > 0, let bytesPerSecond, bytesPerSecond >= 1 else { return nil }
		let seconds = (Double(remainingBytes) / bytesPerSecond).rounded(.up)
		guard seconds < Double(maximumRemainingSeconds) else { return nil }
		let step = seconds < 60 ? 5.0 : 60.0
		return .seconds(Int64((seconds / step).rounded(.up) * step))
	}

	/// The speed, remaining time, or stall text shown beside a transfer. The Home HUD, Settings,
	/// and onboarding share it, so every surface words a transfer the same way.
	package static func transferStatus(
		bytesPerSecond: Double?,
		isStalled: Bool,
		remainingBytes: Int64,
		locale: Locale = .current
	) -> String? {
		guard let bytesPerSecond else {
			return isStalled ? String(localized: "Waiting for network…") : nil
		}
		let rate = byteRate(bytesPerSecond)
		guard
			let remaining = remainingTime(
				remainingBytes: remainingBytes, bytesPerSecond: bytesPerSecond)
		else { return rate }
		let remainingText = remaining.formatted(remainingTimeStyle.locale(locale))
		return String(
			localized: "\(rate) · \(remainingText) left",
			comment:
				"Active transfer status: %1$@ is download speed, %2$@ is estimated time remaining (e.g. '12 MB/s · 4 min left')."
		)
	}

	// A week of remaining time is a rate too low to estimate, so no label is better than one.
	private static let maximumRemainingSeconds: Int64 = 7 * 24 * 3600

	private static var remainingTimeStyle: Duration.UnitsFormatStyle {
		Duration.UnitsFormatStyle(
			allowedUnits: [.days, .hours, .minutes, .seconds],
			width: .abbreviated,
			maximumUnitCount: 2
		)
	}
}

extension DownloadProgress {
	/// The "downloaded of total" text shared by the HUD and onboarding progress rows.
	package var transferSummary: String {
		DownloadProgressFormatting.transferSummary(
			downloadedBytes: downloadedBytes,
			totalBytes: totalBytes
		)
	}

	/// The speed and remaining time, or the stall text, for an active transfer.
	package var transferStatus: String? {
		DownloadProgressFormatting.transferStatus(
			bytesPerSecond: transferRateBytesPerSecond,
			isStalled: isTransferStalled,
			remainingBytes: totalBytes - downloadedBytes
		)
	}
}
