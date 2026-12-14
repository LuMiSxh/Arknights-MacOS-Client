// SPDX-License-Identifier: MPL-2.0

import Foundation
import zlib

/// Traditional PKWARE ZipCrypto decrypter for `cd_key`-protected patch ZIPs.
struct ZipCrypto {
	private var key0: UInt32 = 0x1234_5678
	private var key1: UInt32 = 0x2345_6789
	private var key2: UInt32 = 0x3456_7890

	init(password: String) {
		for byte in password.utf8 {
			updateKeys(byte)
		}
	}

	mutating func decrypt(_ input: Data) -> Data {
		var out = Data(count: input.count)
		out.withUnsafeMutableBytes { dstRaw in
			input.withUnsafeBytes { srcRaw in
				let dst = dstRaw.bindMemory(to: UInt8.self)
				let src = srcRaw.bindMemory(to: UInt8.self)
				for i in 0..<src.count {
					let temp = (key2 | 2) & 0xFFFF
					let streamByte = UInt8(((temp &* (temp ^ 1)) >> 8) & 0xFF)
					let plain = src[i] ^ streamByte
					dst[i] = plain
					updateKeys(plain)
				}
			}
		}
		return out
	}

	private mutating func updateKeys(_ byte: UInt8) {
		key0 = Self.crc32Byte(key0, byte)
		key1 = (key1 &+ (key0 & 0xFF)) &* 134_775_813 &+ 1
		key2 = Self.crc32Byte(key2, UInt8((key1 >> 24) & 0xFF))
	}

	/// One CRC-32 step through zlib's own table.
	private static func crc32Byte(_ crc: UInt32, _ byte: UInt8) -> UInt32 {
		let index = Int((crc ^ UInt32(byte)) & 0xFF)
		return crcTable[index] ^ (crc >> 8)
	}

	private static let crcTable: [UInt32] = {
		guard let table = get_crc_table() else { return [] }
		return (0..<256).map { UInt32(table[$0]) }
	}()
}
