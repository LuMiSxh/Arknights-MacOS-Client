// SPDX-License-Identifier: MPL-2.0

import Darwin
import Foundation

/// Cumulative byte offsets of split archive parts. Construction rejects negative or overflowing
/// sizes, so every later offset calculation stays in range.
struct SplitLayout: Sendable, Equatable {
	let offsets: [UInt64]

	var totalSize: UInt64 { offsets[offsets.count - 1] }

	init(sizes: [Int64]) throws {
		var built: [UInt64] = [0]
		built.reserveCapacity(sizes.count + 1)
		for size in sizes {
			guard let length = UInt64(exactly: size) else {
				throw EndfieldInstallError.invalidArchive("negative part size \(size)")
			}
			let (sum, overflow) = built[built.count - 1].addingReportingOverflow(length)
			guard !overflow else {
				throw EndfieldInstallError.invalidArchive("part sizes overflow")
			}
			built.append(sum)
		}
		offsets = built
	}

	/// The part holding the byte at `offset`.
	func partIndex(containing offset: UInt64) throws -> Int {
		guard offset < totalSize else {
			throw EndfieldInstallError.invalidArchive("offset \(offset) outside parts")
		}
		var low = 0
		var high = offsets.count - 1
		while low < high {
			let mid = (low + high) / 2
			if offsets[mid] <= offset { low = mid + 1 } else { high = mid }
		}
		return low - 1
	}
}

/// Random-access reader spanning one or more split part files.
struct VirtualPartReader: Sendable {
	let layout: SplitLayout
	private let urls: [URL]

	init(sizes: [Int64], urls: [URL]) throws {
		layout = try SplitLayout(sizes: sizes)
		self.urls = urls
	}

	func read(at start: UInt64, length: Int) throws -> Data {
		let (end, overflow) = start.addingReportingOverflow(UInt64(length))
		guard !overflow, end <= layout.totalSize else {
			throw EndfieldInstallError.invalidArchive("read past end of split archive")
		}
		var result = Data(count: length)
		var offset = start
		var filled = 0
		try result.withUnsafeMutableBytes { buffer in
			while offset < end {
				let index = try layout.partIndex(containing: offset)
				let take = Int(min(end, layout.offsets[index + 1]) - offset)
				let destination = UnsafeMutableRawBufferPointer(
					rebasing: buffer[filled..<(filled + take)])
				try Self.read(
					into: destination, from: urls[index],
					at: offset - layout.offsets[index], partIndex: index)
				offset += UInt64(take)
				filled += take
			}
		}
		return result
	}

	private static func read(
		into buffer: UnsafeMutableRawBufferPointer,
		from url: URL,
		at localOffset: UInt64,
		partIndex: Int
	) throws {
		let descriptor = Darwin.open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
		guard descriptor >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
		defer { _ = Darwin.close(descriptor) }
		var done = 0
		while done < buffer.count {
			guard let position = off_t(exactly: localOffset + UInt64(done)) else {
				throw EndfieldInstallError.invalidArchive("part \(partIndex) offset out of range")
			}
			let count = pread(
				descriptor, buffer.baseAddress.map { $0 + done }, buffer.count - done, position)
			if count < 0 {
				if errno == EINTR { continue }
				throw POSIXError(.init(rawValue: errno) ?? .EIO)
			}
			guard count > 0 else {
				throw EndfieldInstallError.invalidArchive("part \(partIndex) shorter than expected")
			}
			done += count
		}
	}
}
