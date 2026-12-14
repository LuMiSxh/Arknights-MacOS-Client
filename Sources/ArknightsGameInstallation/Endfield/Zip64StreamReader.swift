// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Darwin
import Foundation

/// ZIP64 central directory parser over split archive parts.
///
/// Reads the central directory via bounded range fetches and validates every entry path
/// lexically. Every offset and size comes from the archive, so all arithmetic is checked and
/// every offset is bounded by the archive size. `Zip64StreamReader+Extraction.swift` streams the
/// entries to disk.
enum Zip64StreamReader {
	static let eocdSignature: UInt32 = 0x0605_4B50
	static let zip64LocatorSignature: UInt32 = 0x0706_4B50
	static let zip64EOCDSignature: UInt32 = 0x0606_4B50
	static let centralSignature: UInt32 = 0x0201_4B50
	static let localSignature: UInt32 = 0x0403_4B50
	static let zip64ExtraID: UInt16 = 0x0001
	static let flagEncrypted: UInt16 = 0x1
	static let flagDescriptor: UInt16 = 0x8
	static let methodStore: UInt16 = 0
	static let methodDeflate: UInt16 = 8
	static let tailBytes: Int64 = 64 * 1024
	static let chunkBytes = 1024 * 1024

	struct Entry: Sendable, Equatable, Codable {
		let name: String
		let method: UInt16
		let flags: UInt16
		let crc: UInt32
		let compressedSize: UInt64
		let size: UInt64
		let offset: UInt64
		let attributes: UInt32

		var isDirectory: Bool { name.hasSuffix("/") }
		var isEncrypted: Bool { (flags & Zip64StreamReader.flagEncrypted) != 0 }
	}

	struct CentralDirectory: Sendable, Equatable, Codable {
		let entries: [Entry]
		let offset: UInt64
	}

	typealias RangeFetch = @Sendable (Int64, Int64) async throws -> Data

	static func validatedComponents(for name: String) throws -> [String] {
		guard !name.contains("\0") else {
			throw EndfieldInstallError.invalidArchive("entry name contains NUL byte: \(name)")
		}
		let normalized = name.replacing("\\", with: "/")
		if normalized.hasPrefix("/")
			|| (normalized.count >= 2 && normalized[normalized.startIndex].isASCII
				&& normalized[normalized.startIndex].isLetter
				&& normalized[normalized.index(after: normalized.startIndex)] == ":")
		{
			throw EndfieldInstallError.invalidArchive("entry path is absolute: \(name)")
		}
		let trimmed = normalized.hasSuffix("/") ? String(normalized.dropLast()) : normalized
		let parts = trimmed.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
		for part in parts {
			if part.isEmpty || part == "." || part == ".." || part.contains(":") {
				throw EndfieldInstallError.invalidArchive(
					"entry path has unsafe component: \(name)")
			}
		}
		return parts
	}

	static func checkEntry(_ entry: Entry, allowEncrypted: Bool = false) throws -> [String] {
		let mode = mode_t(entry.attributes >> 16)
		if (mode & S_IFMT) == S_IFLNK {
			throw EndfieldInstallError.invalidArchive("entry is a symlink: \(entry.name)")
		}
		if entry.isEncrypted && !allowEncrypted {
			throw EndfieldInstallError.invalidArchive("entry is encrypted: \(entry.name)")
		}
		if entry.method != methodStore && entry.method != methodDeflate {
			throw EndfieldInstallError.invalidArchive(
				"unsupported compression method \(entry.method): \(entry.name)")
		}
		return try validatedComponents(for: entry.name)
	}

	static func readCentralDirectory(
		totalSize: Int64,
		budget: Int = AppConstants.Endfield.centralDirectoryRangeBudgetBytes,
		fetch: RangeFetch
	) async throws -> CentralDirectory {
		guard totalSize >= 22 else {
			throw EndfieldInstallError.invalidArchive("archive smaller than EOCD")
		}
		var spent = 0
		func ranged(_ start: Int64, _ end: Int64) async throws -> Data {
			guard 0 <= start, start <= end, end <= totalSize else {
				throw EndfieldInstallError.invalidArchive("range \(start)..<\(end) outside archive")
			}
			let length = Int(end - start)
			let (total, overflow) = spent.addingReportingOverflow(length)
			guard !overflow, total <= budget else {
				throw EndfieldInstallError.rangeBudgetExceeded(limit: budget)
			}
			spent = total
			let data = try await fetch(start, end)
			guard data.count == length else {
				throw EndfieldInstallError.invalidArchive(
					"short range read at \(start): got \(data.count), expected \(length)")
			}
			return data
		}

		let tailStart = max(0, totalSize - tailBytes)
		let tail = try await ranged(tailStart, totalSize)
		guard let eocdAt = findLastSignature(eocdSignature, in: tail), eocdAt + 22 <= tail.count
		else {
			throw EndfieldInstallError.invalidArchive("no EOCD record in last 64 KiB")
		}

		var entryCount = UInt64(readU16(tail, at: eocdAt + 10))
		var directorySize = UInt64(readU32(tail, at: eocdAt + 12))
		var directoryOffset = UInt64(readU32(tail, at: eocdAt + 16))

		let locatorSize = 20
		let locatorAt = eocdAt - locatorSize
		if locatorAt >= 0 && readU32(tail, at: locatorAt) == zip64LocatorSignature {
			let zip64EOCDSize: Int64 = 56
			guard let recordOffset = Int64(exactly: readU64(tail, at: locatorAt + 8)),
				recordOffset <= totalSize - zip64EOCDSize
			else {
				throw EndfieldInstallError.invalidArchive("ZIP64 EOCD lies outside archive")
			}
			let record: Data
			if recordOffset >= tailStart
				&& recordOffset - tailStart + zip64EOCDSize <= Int64(tail.count)
			{
				let localStart = Int(recordOffset - tailStart)
				record = tail.subdata(in: localStart..<(localStart + Int(zip64EOCDSize)))
			} else {
				record = try await ranged(recordOffset, recordOffset + zip64EOCDSize)
			}
			guard readU32(record, at: 0) == zip64EOCDSignature else {
				throw EndfieldInstallError.invalidArchive("bad ZIP64 EOCD signature")
			}
			entryCount = readU64(record, at: 32)
			directorySize = readU64(record, at: 40)
			directoryOffset = readU64(record, at: 48)
		} else if directorySize == UInt64(UInt32.max)
			|| directoryOffset == UInt64(UInt32.max)
			|| entryCount == UInt64(UInt16.max)
		{
			throw EndfieldInstallError.invalidArchive("ZIP64 sentinel values without locator")
		}

		let (directoryEnd, overflow) = directoryOffset.addingReportingOverflow(directorySize)
		guard !overflow, directoryEnd <= UInt64(totalSize),
			let start = Int64(exactly: directoryOffset), let end = Int64(exactly: directoryEnd)
		else {
			throw EndfieldInstallError.invalidArchive("central directory lies outside archive")
		}
		guard directorySize <= UInt64(budget) else {
			throw EndfieldInstallError.rangeBudgetExceeded(limit: budget)
		}

		let directoryData: Data
		if start >= tailStart && end - tailStart <= Int64(tail.count) {
			let local = Int(start - tailStart)
			directoryData = tail.subdata(in: local..<(local + Int(directorySize)))
		} else {
			directoryData = try await ranged(start, end)
		}

		let entries = try parseCentralDirectory(directoryData)
		guard UInt64(entries.count) == entryCount else {
			throw EndfieldInstallError.invalidArchive(
				"expected \(entryCount) entries, parsed \(entries.count)")
		}
		return CentralDirectory(entries: entries, offset: directoryOffset)
	}

	static func parseCentralDirectory(_ data: Data) throws -> [Entry] {
		var entries: [Entry] = []
		var pos = 0
		let headerSize = 46
		while pos < data.count {
			guard pos + headerSize <= data.count else {
				throw EndfieldInstallError.invalidArchive("central directory truncated")
			}
			guard readU32(data, at: pos) == centralSignature else {
				throw EndfieldInstallError.invalidArchive("bad central directory signature")
			}
			let flags = readU16(data, at: pos + 8)
			let method = readU16(data, at: pos + 10)
			let crc = readU32(data, at: pos + 16)
			let comp32 = readU32(data, at: pos + 20)
			let size32 = readU32(data, at: pos + 24)
			let nameLen = Int(readU16(data, at: pos + 28))
			let extraLen = Int(readU16(data, at: pos + 30))
			let commentLen = Int(readU16(data, at: pos + 32))
			let attrs = readU32(data, at: pos + 38)
			let offset32 = readU32(data, at: pos + 42)
			pos += headerSize
			let end = pos + nameLen + extraLen + commentLen
			guard end <= data.count else {
				throw EndfieldInstallError.invalidArchive("central directory entry truncated")
			}
			let nameData = data.subdata(in: pos..<(pos + nameLen))
			let extraData = data.subdata(in: (pos + nameLen)..<(pos + nameLen + extraLen))
			pos = end

			var size = UInt64(size32)
			var comp = UInt64(comp32)
			var offset = UInt64(offset32)

			var needed: [String] = []
			if size32 == UInt32.max { needed.append("size") }
			if comp32 == UInt32.max { needed.append("comp") }
			if offset32 == UInt32.max { needed.append("offset") }
			if !needed.isEmpty {
				let resolved = try parseZip64Extra(extraData, needed: needed)
				if let v = resolved["size"] { size = v }
				if let v = resolved["comp"] { comp = v }
				if let v = resolved["offset"] { offset = v }
			}
			entries.append(
				Entry(
					name: String(decoding: nameData, as: UTF8.self),
					method: method,
					flags: flags,
					crc: crc,
					compressedSize: comp,
					size: size,
					offset: offset,
					attributes: attrs
				))
		}
		return entries
	}

	private static func parseZip64Extra(_ extra: Data, needed: [String]) throws -> [String: UInt64]
	{
		var pos = 0
		while pos + 4 <= extra.count {
			let id = readU16(extra, at: pos)
			let len = Int(readU16(extra, at: pos + 2))
			pos += 4
			guard pos + len <= extra.count else { break }
			if id == zip64ExtraID {
				guard len >= needed.count * 8 else {
					throw EndfieldInstallError.invalidArchive("ZIP64 extra field too short")
				}
				var out: [String: UInt64] = [:]
				for (i, key) in needed.enumerated() {
					out[key] = readU64(extra, at: pos + i * 8)
				}
				return out
			}
			pos += len
		}
		throw EndfieldInstallError.invalidArchive("missing ZIP64 extra field")
	}

	private static func findLastSignature(_ sig: UInt32, in data: Data) -> Int? {
		guard data.count >= 4 else { return nil }
		for i in stride(from: data.count - 4, through: 0, by: -1) {
			if readU32(data, at: i) == sig { return i }
		}
		return nil
	}

	static func readU16(_ data: Data, at offset: Int) -> UInt16 {
		UInt16(data[data.startIndex + offset])
			| (UInt16(data[data.startIndex + offset + 1]) << 8)
	}

	static func readU32(_ data: Data, at offset: Int) -> UInt32 {
		UInt32(readU16(data, at: offset)) | (UInt32(readU16(data, at: offset + 2)) << 16)
	}

	static func readU64(_ data: Data, at offset: Int) -> UInt64 {
		UInt64(readU32(data, at: offset)) | (UInt64(readU32(data, at: offset + 4)) << 32)
	}
}
