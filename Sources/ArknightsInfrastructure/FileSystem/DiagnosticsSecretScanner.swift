// SPDX-License-Identifier: MPL-2.0

import Foundation

/// Finds `key: value`, `key=value`, and `"key": "value"` pairs whose key names an account,
/// device, or credential, and replaces the value.
///
/// It scans bytes once instead of running a regex per key: logs reach tens of megabytes, and
/// every `:` in a timestamp is a candidate. Only ASCII delimiters are cut, so UTF-8 stays intact.
enum DiagnosticsSecretScanner {
	/// Key fragments, matched case-insensitively anywhere in the key.
	private static let tokenStems = [
		"uid", "token", "secret", "passwd", "password", "signature", "sign", "session", "ticket",
		"openid", "guid", "deviceid", "device_id", "sdid", "imei", "email", "e_mail", "phone",
		"mobile", "remote_ip", "apikey", "api_key", "accesskey", "access_key", "privatekey",
		"private_key", "credential", "username", "user_name", "account",
	]
	/// Keys whose unquoted value is free text or a whole header, so it runs to the line end.
	private static let lineStems = ["nickname", "nick_name", "cookie", "authorization"]

	private static let colon = UInt8(ascii: ":")
	private static let equals = UInt8(ascii: "=")
	private static let newline = UInt8(ascii: "\n")
	private static let carriageReturn = UInt8(ascii: "\r")
	private static let space = UInt8(ascii: " ")
	private static let tab = UInt8(ascii: "\t")
	private static let doubleQuote = UInt8(ascii: "\"")
	private static let singleQuote = UInt8(ascii: "'")

	/// `text` with each sensitive value replaced by `marker`. A quoted value keeps its quotes.
	static func redactKeyedValues(in text: String) -> String {
		let bytes = Array(text.utf8)
		var output: [UInt8] = []
		var copied = 0
		var position = 0
		while position < bytes.count {
			defer { position += 1 }
			guard bytes[position] == colon || bytes[position] == equals,
				let key = key(endingBefore: position, in: bytes, notBefore: copied),
				let value = value(after: position, in: bytes, wholeLine: key)
			else { continue }
			output.append(contentsOf: bytes[copied..<value.lowerBound])
			output.append(contentsOf: DiagnosticsRedaction.marker.utf8)
			copied = value.upperBound
			position = value.upperBound - 1
		}
		guard copied > 0 else { return text }
		output.append(contentsOf: bytes[copied...])
		return String(decoding: output, as: UTF8.self)
	}

	/// Whether the sensitive key that ends before `delimiter` takes a whole-line value; nil when
	/// the key is not sensitive.
	private static func key(
		endingBefore delimiter: Int, in bytes: [UInt8], notBefore floor: Int
	) -> Bool? {
		var end = delimiter
		while end > floor, bytes[end - 1] == space || bytes[end - 1] == tab { end -= 1 }
		if end > floor, bytes[end - 1] == doubleQuote || bytes[end - 1] == singleQuote { end -= 1 }
		var start = end
		while start > floor, isKeyByte(bytes[start - 1]) { start -= 1 }
		guard start < end else { return nil }
		let key = String(decoding: bytes[start..<end], as: UTF8.self).lowercased()
		if lineStems.contains(where: key.contains) { return true }
		if tokenStems.contains(where: key.contains) { return false }
		return nil
	}

	/// The range of the value after `delimiter`, without its quotes.
	private static func value(
		after delimiter: Int, in bytes: [UInt8], wholeLine: Bool
	) -> Range<Int>? {
		var start = delimiter + 1
		while start < bytes.count, bytes[start] == space || bytes[start] == tab { start += 1 }
		guard start < bytes.count, bytes[start] != newline, bytes[start] != carriageReturn else {
			return nil
		}
		let first = bytes[start]
		if first == doubleQuote || first == singleQuote {
			var end = start + 1
			while end < bytes.count, bytes[end] != first, bytes[end] != newline { end += 1 }
			guard end < bytes.count, bytes[end] == first else { return nil }
			return (start + 1)..<end
		}
		var end = start
		while end < bytes.count, !isValueEnd(bytes[end], wholeLine: wholeLine) { end += 1 }
		return end > start ? start..<end : nil
	}

	private static func isKeyByte(_ byte: UInt8) -> Bool {
		switch byte {
		case UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "a")...UInt8(ascii: "z"),
			UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "_"), UInt8(ascii: "."),
			UInt8(ascii: "-"), 0x80...:
			true
		default:
			false
		}
	}

	private static func isValueEnd(_ byte: UInt8, wholeLine: Bool) -> Bool {
		if byte == newline || byte == carriageReturn { return true }
		if wholeLine { return false }
		switch byte {
		case space, tab, UInt8(ascii: ","), UInt8(ascii: ";"), UInt8(ascii: "&"), UInt8(ascii: "}"),
			UInt8(ascii: "]"), doubleQuote, singleQuote:
			return true
		default:
			return false
		}
	}
}
