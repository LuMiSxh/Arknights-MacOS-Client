// SPDX-License-Identifier: MPL-2.0

import Foundation

/// Removes the account's home path, user name, URL query strings, and secrets from log text.
///
/// Secrets are the values of keys that name an account, device, or credential (`uid`,
/// `token`, `nickname`, `machineguid`, `sign`, `cookie`, and similar), bearer tokens, JWTs,
/// and email addresses. The key stays, so a log still shows which field was present.
///
/// This lowers accidental disclosure. It does not make a log safe to share unreviewed.
package struct DiagnosticsRedaction: Sendable {

	let homeDirectory: String
	let userName: String

	package init(homeDirectory: String, userName: String) {
		self.homeDirectory = homeDirectory
		self.userName = userName
	}

	func redact(_ text: String) -> String {
		var result = text
		if homeDirectory.count > 1 {
			result = replaceHomeDirectory(in: result)
		}
		result = redactUserName(in: result)
		if result.contains("?") {
			// Built per call because `Regex` is not `Sendable`; callers pass chunks, not lines.
			let urlQuery = /(https?:\/\/[^\s?#"'<>]*)\?[^\s"'<>#]*/
			result = result.replacing(urlQuery) { String($0.output.1) }
		}
		return redactSecrets(in: result)
	}

	/// Replaces credentials and account identifiers. Regexes are built per call because `Regex` is not `Sendable`.
	private func redactSecrets(in text: String) -> String {
		var result = DiagnosticsSecretScanner.redactKeyedValues(in: text)
		if result.contains("@") {
			result = result.replacing(/[\w.+-]+@[\w-]+(?:\.[\w-]+)+/, with: Self.marker)
		}
		if result.contains("eyJ") {
			result = result.replacing(/\beyJ[\w-]{5,}\.[\w-]{5,}\.[\w-]*/, with: Self.marker)
		}
		if result.range(of: "bearer", options: .caseInsensitive) != nil {
			result = result.replacing(/(?i)\b(bearer\s+)[\w.~+\/=-]{8,}/) {
				"\($0.output.1)\(Self.marker)"
			}
		}
		return result
	}

	static let marker = "<redacted>"

	/// Replaces the home path only at a path boundary, so `/Users/lu` leaves `/Users/lucy` intact.
	private func replaceHomeDirectory(in text: String) -> String {
		var result = ""
		var cursor = text.startIndex
		for match in text.ranges(of: homeDirectory) {
			let atBoundary = match.upperBound == text.endIndex || text[match.upperBound] == "/"
			guard atBoundary else { continue }
			result += text[cursor..<match.lowerBound]
			result += "~"
			cursor = match.upperBound
		}
		result += text[cursor...]
		return result
	}

	/// Replaces the user name only where it stands alone, so a short name inside a word stays intact.
	/// `/` is not a word character, so a path component such as `/Users/<name>` still counts.
	private func redactUserName(in text: String) -> String {
		guard !userName.isEmpty else { return text }
		var result = ""
		var cursor = text.startIndex
		for match in text.ranges(of: userName) {
			let precededByWord =
				match.lowerBound > text.startIndex
				&& text[text.index(before: match.lowerBound)].isWordCharacter
			let followedByWord =
				match.upperBound < text.endIndex
				&& text[match.upperBound].isWordCharacter
			result += text[cursor..<match.lowerBound]
			result += precededByWord || followedByWord ? userName : "<user>"
			cursor = match.upperBound
		}
		result += text[cursor...]
		return result
	}
}

extension Character {
	fileprivate var isWordCharacter: Bool { isLetter || isNumber || self == "_" }
}
