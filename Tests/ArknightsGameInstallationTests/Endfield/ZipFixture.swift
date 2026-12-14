// SPDX-License-Identifier: MPL-2.0

import Foundation
import zlib

@testable import ArknightsGameInstallation

/// A minimal in-memory ZIP writer. Fields that a real archive keeps consistent can be overridden
/// to build hostile archives.
enum ZipFixture {
	struct File {
		var name: String
		var data: Data
		var deflate = false
		/// Replaces the central directory CRC32.
		var crcOverride: UInt32?
		/// Replaces the uncompressed size in both headers.
		var declaredSize: UInt32?
		/// Unix mode in the high half of the external attributes.
		var unixMode: UInt32 = 0
		/// Writes this local header offset through a ZIP64 extra field.
		var zip64Offset: UInt64?
	}

	static func archive(_ files: [File]) -> Data {
		var body = Data()
		var central = Data()
		for file in files {
			let localOffset = UInt32(body.count)
			let nameData = Data(file.name.utf8)
			let crc = file.crcOverride ?? crc32Value(of: file.data)
			let compressed = file.deflate ? rawDeflate(file.data) : file.data
			let method =
				file.deflate ? Zip64StreamReader.methodDeflate : Zip64StreamReader.methodStore
			let size = file.declaredSize ?? UInt32(file.data.count)

			appendU32(&body, Zip64StreamReader.localSignature)
			appendU16(&body, 20)
			appendU16(&body, 0)
			appendU16(&body, method)
			appendU32(&body, 0)
			appendU32(&body, crc)
			appendU32(&body, UInt32(compressed.count))
			appendU32(&body, size)
			appendU16(&body, UInt16(nameData.count))
			appendU16(&body, 0)
			body.append(nameData)
			body.append(compressed)

			var extra = Data()
			if let offset = file.zip64Offset {
				appendU16(&extra, Zip64StreamReader.zip64ExtraID)
				appendU16(&extra, 8)
				appendU64(&extra, offset)
			}
			appendU32(&central, Zip64StreamReader.centralSignature)
			appendU16(&central, 20)
			appendU16(&central, 20)
			appendU16(&central, 0)
			appendU16(&central, method)
			appendU32(&central, 0)
			appendU32(&central, crc)
			appendU32(&central, UInt32(compressed.count))
			appendU32(&central, size)
			appendU16(&central, UInt16(nameData.count))
			appendU16(&central, UInt16(extra.count))
			appendU16(&central, 0)
			appendU16(&central, 0)
			appendU16(&central, 0)
			appendU32(&central, file.unixMode << 16)
			appendU32(&central, file.zip64Offset == nil ? localOffset : UInt32.max)
			central.append(nameData)
			central.append(extra)
		}
		let directoryOffset = UInt32(body.count)
		body.append(central)
		appendU32(&body, Zip64StreamReader.eocdSignature)
		appendU16(&body, 0)
		appendU16(&body, 0)
		appendU16(&body, UInt16(files.count))
		appendU16(&body, UInt16(files.count))
		appendU32(&body, UInt32(central.count))
		appendU32(&body, directoryOffset)
		appendU16(&body, 0)
		return body
	}

	/// Deterministic bytes that deflate poorly, so entries span several parts.
	static func noise(count: Int, seed: UInt32) -> Data {
		var state = seed
		return Data(
			(0..<count).map { _ in
				state = state &* 1_664_525 &+ 1_013_904_223
				return UInt8(truncatingIfNeeded: state >> 24)
			})
	}

	static func crc32Value(of data: Data) -> UInt32 {
		data.withUnsafeBytes {
			UInt32(
				truncatingIfNeeded: crc32(
					0, $0.bindMemory(to: Bytef.self).baseAddress, uInt($0.count)))
		}
	}

	private static func rawDeflate(_ input: Data) -> Data {
		var stream = z_stream()
		deflateInit2_(
			&stream, Z_DEFAULT_COMPRESSION, Z_DEFLATED, -MAX_WBITS, 8, Z_DEFAULT_STRATEGY,
			ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
		defer { deflateEnd(&stream) }
		var out = Data(count: input.count + 64)
		let written: Int = input.withUnsafeBytes { inRaw in
			out.withUnsafeMutableBytes { outRaw in
				stream.next_in = UnsafeMutablePointer(
					mutating: inRaw.bindMemory(to: Bytef.self).baseAddress)
				stream.avail_in = uInt(inRaw.count)
				stream.next_out = outRaw.bindMemory(to: Bytef.self).baseAddress
				stream.avail_out = uInt(outRaw.count)
				_ = deflate(&stream, Z_FINISH)
				return outRaw.count - Int(stream.avail_out)
			}
		}
		out.removeSubrange(written..<out.count)
		return out
	}

	private static func appendU16(_ data: inout Data, _ value: UInt16) {
		data.append(UInt8(value & 0xFF))
		data.append(UInt8(value >> 8))
	}

	private static func appendU32(_ data: inout Data, _ value: UInt32) {
		for shift in stride(from: 0, to: 32, by: 8) {
			data.append(UInt8((value >> shift) & 0xFF))
		}
	}

	private static func appendU64(_ data: inout Data, _ value: UInt64) {
		for shift in stride(from: 0, to: 64, by: 8) {
			data.append(UInt8((value >> shift) & 0xFF))
		}
	}
}
