// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Darwin
import Foundation
import zlib

/// A fully local archive: its central directory and a reader over its single file.
struct LocalZipArchive: Sendable {
	let directory: Zip64StreamReader.CentralDirectory
	let reader: VirtualPartReader
}

extension Zip64StreamReader {
	static func openLocalArchive(at url: URL) async throws -> LocalZipArchive {
		let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
		guard let size = (attributes[.size] as? NSNumber)?.int64Value else {
			throw EndfieldInstallError.invalidArchive("cannot stat archive")
		}
		let reader = try VirtualPartReader(sizes: [size], urls: [url])
		let directory = try await readCentralDirectory(totalSize: size) { start, end in
			try reader.read(at: UInt64(start), length: Int(end - start))
		}
		return LocalZipArchive(directory: directory, reader: reader)
	}

	/// Validates every entry first, then extracts them all into `root`.
	@concurrent
	static func extractAll(
		_ archive: LocalZipArchive,
		into root: InstallerDirectory,
		password: String? = nil,
		log: LauncherLog? = nil
	) async throws {
		let validated = try archive.directory.entries.map {
			($0, try checkEntry($0, allowEncrypted: password != nil))
		}
		for (entry, parts) in validated {
			try await extract(
				entry, parts: parts, from: archive.reader, into: root, password: password,
				log: log)
		}
	}

	/// Extracts one validated entry to `<destination>.part`, checks size and CRC32, and renames.
	/// A directory entry only creates the directory.
	@concurrent
	static func extract(
		_ entry: Entry,
		parts: [String],
		from reader: VirtualPartReader,
		into root: InstallerDirectory,
		password: String? = nil,
		log: LauncherLog? = nil
	) async throws {
		try Task.checkCancellation()
		let destination = try root.archiveDestination(parts: parts, isDirectory: entry.isDirectory)
		guard !entry.isDirectory else { return }
		let payload = try openPayload(of: entry, reader: reader, password: password)
		let partial = destination.sibling(named: destination.name + ".part")
		do {
			let (written, crc) = try withPartialFile(at: partial.url, log: log) { handle, _ in
				try handle.truncate(atOffset: 0)
				return try copyPayload(payload, of: entry, reader: reader, to: handle)
			}
			guard written == entry.size && UInt32(truncatingIfNeeded: crc) == entry.crc else {
				throw EndfieldInstallError.invalidArchive("size or CRC32 mismatch: \(entry.name)")
			}
			try partial.rename(to: destination)
		} catch {
			// best effort: remove app-owned partial extraction file
			try? FileManager.default.removeItem(at: partial.url)
			throw error
		}
	}

	private struct Payload {
		let start: UInt64
		let compressedSize: UInt64
		let crypto: ZipCrypto?
	}

	/// Checks the local header against the central directory and locates the entry data.
	private static func openPayload(
		of entry: Entry,
		reader: VirtualPartReader,
		password: String?
	) throws -> Payload {
		let header = try reader.read(at: entry.offset, length: 30)
		guard readU32(header, at: 0) == localSignature else {
			throw EndfieldInstallError.invalidArchive("bad local header signature: \(entry.name)")
		}
		let localFlags = readU16(header, at: 6)
		guard readU16(header, at: 8) == entry.method else {
			throw EndfieldInstallError.invalidArchive("local method mismatch: \(entry.name)")
		}
		let localCRC = readU32(header, at: 14)
		let localComp = readU32(header, at: 18)
		let localSize = readU32(header, at: 22)
		if (localFlags & flagDescriptor) == 0 {
			if localCRC != entry.crc
				|| (localComp != UInt32.max && UInt64(localComp) != entry.compressedSize)
				|| (localSize != UInt32.max && UInt64(localSize) != entry.size)
			{
				throw EndfieldInstallError.invalidArchive("local header mismatch: \(entry.name)")
			}
		}

		let headerLength = 30 + UInt64(readU16(header, at: 26)) + UInt64(readU16(header, at: 28))
		let (dataStart, startOverflow) = entry.offset.addingReportingOverflow(headerLength)
		let (dataEnd, endOverflow) = dataStart.addingReportingOverflow(entry.compressedSize)
		guard !startOverflow, !endOverflow, dataEnd <= reader.layout.totalSize else {
			throw EndfieldInstallError.invalidArchive("entry data outside archive: \(entry.name)")
		}

		guard entry.isEncrypted else {
			return Payload(start: dataStart, compressedSize: entry.compressedSize, crypto: nil)
		}
		guard let password else {
			throw EndfieldInstallError.invalidArchive("encrypted entry without password")
		}
		guard entry.compressedSize >= 12 else {
			throw EndfieldInstallError.invalidArchive("encrypted header truncated")
		}
		var decrypter = ZipCrypto(password: password)
		let decryptedHeader = decrypter.decrypt(try reader.read(at: dataStart, length: 12))
		if (localFlags & flagDescriptor) == 0 && decryptedHeader[11] != UInt8(entry.crc >> 24) {
			throw EndfieldInstallError.invalidArchive("wrong archive password for \(entry.name)")
		}
		return Payload(
			start: dataStart + 12, compressedSize: entry.compressedSize - 12, crypto: decrypter)
	}

	/// Streams the payload into `handle`. Returns the written size and the CRC32.
	private static func copyPayload(
		_ payload: Payload,
		of entry: Entry,
		reader: VirtualPartReader,
		to handle: FileHandle
	) throws -> (written: UInt64, crc: uLong) {
		let inflater = entry.method == methodDeflate ? try Inflater(entry: entry) : nil
		var crypto = payload.crypto
		var crc: uLong = 0
		var written: UInt64 = 0
		var consumed: UInt64 = 0
		while consumed < payload.compressedSize {
			try Task.checkCancellation()
			let take = Int(min(UInt64(chunkBytes), payload.compressedSize - consumed))
			var block = try reader.read(at: payload.start + consumed, length: take)
			consumed += UInt64(take)
			if var decrypter = crypto {
				block = decrypter.decrypt(block)
				crypto = decrypter
			}
			if let inflater {
				try inflater.inflate(block, entry: entry) { output in
					written += UInt64(output.count)
					guard written <= entry.size else {
						throw EndfieldInstallError.invalidArchive(
							"entry inflates past declared size: \(entry.name)")
					}
					crc = output.withUnsafeBytes {
						crc32(crc, $0.bindMemory(to: Bytef.self).baseAddress, uInt($0.count))
					}
					try handle.write(contentsOf: output)
				}
			} else {
				written += UInt64(block.count)
				guard written <= entry.size else {
					throw EndfieldInstallError.invalidArchive("entry exceeds size: \(entry.name)")
				}
				crc = block.withUnsafeBytes {
					crc32(crc, $0.bindMemory(to: Bytef.self).baseAddress, uInt($0.count))
				}
				try handle.write(contentsOf: block)
			}
		}
		if let inflater, !inflater.reachedEnd {
			throw EndfieldInstallError.invalidArchive("deflate stream incomplete: \(entry.name)")
		}
		return (written, crc)
	}
}

/// Raw-deflate decoder that hands each produced chunk to a sink.
private final class Inflater {
	private var stream = z_stream()
	private var buffer = [UInt8](repeating: 0, count: Zip64StreamReader.chunkBytes)
	private(set) var reachedEnd = false

	init(entry: Zip64StreamReader.Entry) throws {
		let status = inflateInit2_(
			&stream, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
		guard status == Z_OK else {
			throw EndfieldInstallError.invalidArchive(
				"zlib inflateInit2 failed: \(status): \(entry.name)")
		}
	}

	deinit { inflateEnd(&stream) }

	func inflate(
		_ input: Data,
		entry: Zip64StreamReader.Entry,
		sink: (Data) throws -> Void
	) throws {
		try input.withUnsafeBytes { rawIn in
			guard let base = rawIn.bindMemory(to: Bytef.self).baseAddress else { return }
			stream.next_in = UnsafeMutablePointer(mutating: base)
			stream.avail_in = uInt(rawIn.count)
			while stream.avail_in > 0 && !reachedEnd {
				try Task.checkCancellation()
				let produced = buffer.withUnsafeMutableBufferPointer { out -> Int in
					stream.next_out = out.baseAddress
					stream.avail_out = uInt(out.count)
					let status = zlib.inflate(&stream, Z_NO_FLUSH)
					if status == Z_STREAM_END { reachedEnd = true }
					return status == Z_OK || status == Z_STREAM_END || status == Z_BUF_ERROR
						? out.count - Int(stream.avail_out) : -Int(status)
				}
				guard produced >= 0 else {
					throw EndfieldInstallError.invalidArchive(
						"zlib inflate error \(-produced): \(entry.name)")
				}
				if produced > 0 { try sink(Data(buffer[0..<produced])) }
			}
		}
	}
}

extension InstallerDirectory {
	/// Resolves `parts` below this directory without following links, creating missing parent
	/// directories. A directory destination is created. Rejects an existing entry of the wrong
	/// type.
	func archiveDestination(parts: [String], isDirectory: Bool) throws -> InstallerFile {
		do {
			let file = try self.file(at: parts.joined(separator: "/"), createParents: true)
			if let status = try file.stat() {
				guard status.st_mode & S_IFMT == (isDirectory ? S_IFDIR : S_IFREG) else {
					throw EndfieldInstallError.invalidArchive(
						"destination has the wrong type: \(file.url.path)")
				}
			} else if isDirectory {
				try FileManager.default.createDirectory(
					at: file.url, withIntermediateDirectories: false)
			}
			return file
		} catch let error as InstallerFileSystemError {
			throw error.installerError
		}
	}
}
