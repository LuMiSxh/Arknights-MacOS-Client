// SPDX-License-Identifier: MPL-2.0

import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsInfrastructure

/// Privacy contract: a diagnostics log never carries account IDs, tokens, or similar secrets.
struct DiagnosticsSecretRedactionTests {
	private let redaction = DiagnosticsRedaction(homeDirectory: "/Users/tester", userName: "tester")

	@Test(arguments: [
		// SDK log style: `key:value` and `key :value`.
		("[info] [a.cpp:9] nickname:Some Player_01", "[info] [a.cpp:9] nickname:<redacted>"),
		(
			"[info] [UID] bilibili uid channel uid :12345678901",
			"[info] [UID] bilibili uid channel uid :<redacted>"
		),
		(
			"[info] machineguid: 1a2b3c4d-1111-2222-3333-444455556666",
			"[info] machineguid: <redacted>"
		),
		("remote_ip: 203.0.113.7", "remote_ip: <redacted>"),
		// JSON, quoted and bare values.
		(#"{"uid":"98765","env":"prod"}"#, #"{"uid":"<redacted>","env":"prod"}"#),
		(
			#"{"access_token": "abc.def", "region": "cn"}"#,
			#"{"access_token": "<redacted>", "region": "cn"}"#
		),
		(#"{"channel_uid":123456,"channel":1}"#, #"{"channel_uid":<redacted>,"channel":1}"#),
		// JSON escaped into a string, once and twice.
		(
			#"body="{\"token\":\"abc123\",\"uid\":42}""#,
			#"body="{\"token\":\"<redacted>\",\"uid\":<redacted>}""#
		),
		(
			#"{\\\"access_token\\\": \\\"ab\\\\\\\"cd\\\", \\\"env\\\":1}"#,
			#"{\\\"access_token\\\": \\\"<redacted>\\\", \\\"env\\\":1}"#
		),
		(#"{\"token\":\"cut off at the end"#, #"{\"token\":\"<redacted>"#),
		// Quotes inside a value.
		(#"{"token":"ab\"cd","env":1}"#, #"{"token":"<redacted>","env":1}"#),
		(#"nickname: \"The\" Doctor#1234"#, #"nickname: \"<redacted>"#),
		(#"Cookie: "a"; sid=abc"#, #"Cookie: "<redacted>"#),
		(
			#"{\"nickname\":\"The\" Doctor\",\"level\":5}"#,
			#"{\"nickname\":\"<redacted>\",\"level\":5}"#
		),
		// key=value and query-like parameters.
		("login sessionToken=Zm9vYmFy&region=cn", "login sessionToken=<redacted>&region=cn"),
		(
			"sign=0123456789abcdef refresh_token='qwe rty'",
			"sign=<redacted> refresh_token='<redacted>'"
		),
		// Headers.
		("Authorization: Bearer abc123.def-456", "Authorization: <redacted>"),
		("Cookie: a=1; b=2", "Cookie: <redacted>"),
		("sent header authorization=Basic dXNlcjpwYXNz", "sent header authorization=<redacted>"),
		("body Bearer abc123.def-456 end", "body Bearer <redacted> end"),
		// Generic patterns.
		("jwt eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjMifQ.c2lnbmF0dXJl ok", "jwt <redacted> ok"),
		("mail someone.name+tag@example.org sent", "mail <redacted> sent"),
		// Home path and user name still apply, and harmless text stays.
		("open /Users/tester/x uid:42", "open ~/x uid:<redacted>"),
		("design assign version:1.2.3.4", "design assign version:1.2.3.4"),
	])
	func redactsSecrets(input: String, expected: String) {
		#expect(redaction.redact(input) == expected)
	}

	/// A file with NUL bytes is not text, so it cannot be redacted safely and stays out.
	@Test
	func excludesABinaryLog() async throws {
		let directory = try TemporaryDirectory("DiagnosticsSecretRedactionTests")
		defer { directory.remove() }
		let source = directory.url.appending(path: "binary.log")
		try Data([0x75, 0x69, 0x64, 0x3A, 0x31, 0x00, 0x02]).write(to: source)
		let text = directory.url.appending(path: "text.log")
		try Data("uid:7\n".utf8).write(to: text)

		let archive = try await DiagnosticsBundle.write(
			[
				.init(archivePath: "Logs/binary.log", content: .redactedLog(source)),
				.init(archivePath: "Logs/text.log", content: .redactedLog(text)),
			],
			readme: "", named: "SecretRedaction", to: directory.url.appending(path: "out"),
			redaction: redaction, reportCleanupFailure: { _ in })

		let extracted = directory.url.appending(path: "extracted")
		let process = Process()
		process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
		process.arguments = ["-x", "-k", archive.path, extracted.path]
		try process.run()
		process.waitUntilExit()
		#expect(
			!FileManager.default.fileExists(
				atPath: extracted.appending(path: "Logs/binary.log").path))
		#expect(
			try String(contentsOf: extracted.appending(path: "Logs/text.log"), encoding: .utf8)
				== "uid:<redacted>\n")
	}
}
