// SPDX-License-Identifier: MPL-2.0

import Foundation

/// Finds `key: value`, `key=value`, and `"key": "value"` pairs whose key names an account,
/// device, or credential, and replaces the value. Quotes can be backslash-escaped, as in JSON
/// that is embedded in a string.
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
	private static let backslash = UInt8(ascii: "\\")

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
		if end > floor, bytes[end - 1] == doubleQuote || bytes[end - 1] == singleQuote {
			end -= 1
			while end > floor, bytes[end - 1] == backslash { end -= 1 }
		}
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
		var quote = start
		while quote < bytes.count, bytes[quote] == backslash { quote += 1 }
		if quote < bytes.count, bytes[quote] == doubleQuote || bytes[quote] == singleQuote {
			return quotedValue(
				openedAt: quote, escapes: quote - start, in: bytes, wholeLine: wholeLine)
		}
		var end = start
		while end < bytes.count, !isValueEnd(bytes[end], wholeLine: wholeLine) { end += 1 }
		return end > start ? start..<end : nil
	}

	/// The value between quotes. A quote closes it unless more backslashes precede it than the
	/// opening one, which marks a quote inside the value. A whole-line value is free text and can
	/// hold unmarked quotes, so there a quote closes it only at the end of its field. Without a
	/// closing quote, the value runs to the line end.
	private static func quotedValue(
		openedAt quote: Int, escapes: Int, in bytes: [UInt8], wholeLine: Bool
	) -> Range<Int>? {
		let start = quote + 1
		var end = start
		var backslashes = 0
		while end < bytes.count, bytes[end] != newline, bytes[end] != carriageReturn {
			if bytes[end] == bytes[quote], backslashes <= escapes,
				!wholeLine || isFieldEnd(end + 1, in: bytes)
			{
				return start..<(end - backslashes)
			}
			backslashes = bytes[end] == backslash ? backslashes + 1 : 0
			end += 1
		}
		return end > start ? start..<end : nil
	}

	private static func isFieldEnd(_ position: Int, in bytes: [UInt8]) -> Bool {
		var next = position
		while next < bytes.count, bytes[next] == space || bytes[next] == tab { next += 1 }
		guard next < bytes.count else { return true }
		switch bytes[next] {
		case newline, carriageReturn, UInt8(ascii: ","), UInt8(ascii: "}"), UInt8(ascii: "]"):
			return true
		default:
			return false
		}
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
