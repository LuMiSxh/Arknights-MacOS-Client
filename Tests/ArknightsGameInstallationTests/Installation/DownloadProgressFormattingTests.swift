// SPDX-License-Identifier: MPL-2.0

import Testing

@testable import ArknightsGameInstallation

struct DownloadProgressFormattingTests {
	@Test(
		arguments: [
			(Int64(10_000_000), 1_000_000.0, "1 MB/s · 10 sec left"),
			(Int64(12_000_000), 1_000_000.0, "1 MB/s · 15 sec left"),
			(Int64(90_000_000), 1_000_000.0, "1 MB/s · 2 min left"),
			(Int64(3_900_000_000), 1_000_000.0, "1 MB/s · 1 hr, 5 min left"),
			(Int64(0), 1_000_000.0, "1 MB/s"),
			// More than a week at this rate is too uncertain to show.
			(Int64(700_000_000_000), 1_000.0, "1 KB/s"),
		] as [(Int64, Double, String)]
	)
	func transferStatusShowsRateAndRoundedRemainingTime(
		remaining: Int64, rate: Double, expected: String
	) {
		let status = DownloadProgressFormatting.transferStatus(
			bytesPerSecond: rate, isStalled: false, remainingBytes: remaining)

		#expect(status == expected)
	}

	@Test
	func stalledTransferShowsWaitingTextAndNoEstimate() {
		let status = DownloadProgressFormatting.transferStatus(
			bytesPerSecond: nil, isStalled: true, remainingBytes: 5_000_000)

		#expect(status == "Waiting for network…")
	}

	@Test
	func unmeasuredTransferShowsNothing() {
		let status = DownloadProgressFormatting.transferStatus(
			bytesPerSecond: nil, isStalled: false, remainingBytes: 5_000_000)

		#expect(status == nil)
	}
}
