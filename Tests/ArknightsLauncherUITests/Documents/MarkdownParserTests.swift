// SPDX-License-Identifier: MPL-2.0

import Foundation
import Testing

@testable import ArknightsLauncherUI

struct MarkdownParserTests {
	@Test func remoteMarkdownKeepsOnlyHTTPSLinks() {
		let source =
			"[site](https://example.com/a) [plain](http://example.com) [file](file:///etc/passwd) [empty](https:)"

		let blocks = MarkdownParser(source: source).blocks

		guard case .paragraph(let text)? = blocks.first, blocks.count == 1 else {
			Issue.record("Expected one paragraph, got \(blocks)")
			return
		}
		#expect(String(text.characters) == "site plain file empty")
		#expect(text.runs.compactMap { $0.link }.map(\.absoluteString) == ["https://example.com/a"])
	}

	@Test func documentsSplitIntoVisibleBlocks() {
		let source = """
			---
			title: Example
			---
			# Heading
			> [!NOTE]
			> Quoted line
			> Second line

			- First item
			  - Nested item

			  Continued paragraph

			1. Ordered one
			2. ```
			   let code = 1
			   ```

			| Name | Value |
			| --- | --- |
			|  |  |
			|  | 2 |

			---
			"""
		var note = AttributedString("Note")
		note.inlinePresentationIntent = .stronglyEmphasized
		// Foundation also records the source delimiter from macOS 26 on. Nothing draws it.
		func item(_ text: String, _ delimiter: Character) -> AttributedString {
			var item = AttributedString(text)
			if #available(macOS 26, *) { item.listItemDelimiter = delimiter }
			return item
		}

		#expect(
			MarkdownParser(source: source).blocks == [
				.heading(level: 1, AttributedString("Heading")),
				.paragraph(note),
				.paragraph(AttributedString("Quoted line\nSecond line")),
				.listItem(marker: .bullet, depth: 1, item("First item", "-")),
				.listItem(marker: .bullet, depth: 2, item("Nested item", "-")),
				.listItem(marker: nil, depth: 1, item("Continued paragraph", "-")),
				.listItem(marker: .number(1), depth: 1, item("Ordered one", ".")),
				.listItem(marker: .number(2), depth: 1, AttributedString()),
				.code("let code = 1"),
				.table([
					[AttributedString("Name"), AttributedString("Value")],
					[AttributedString(), AttributedString()],
					[AttributedString(), AttributedString("2")],
				]),
				.divider,
			])
	}

	@Test func plainTextLinksOnlyHTTPSAddresses() {
		let source =
			"Kornel Lesiński https://example.com/a (https://example.org/b) <https://example.net/c>: http://example.com/d mail@example.com NOTICE.md example.com/e"

		let text = MarkdownParser.linkifiedPlainText(source)

		#expect(String(text.characters) == source)
		let linkedText = text.runs.compactMap { run -> String? in
			guard run.link != nil else { return nil }
			return String(text[run.range].characters)
		}
		#expect(
			linkedText == [
				"https://example.com/a",
				"https://example.org/b",
				"https://example.net/c",
			]
		)
		#expect(
			text.runs.compactMap { $0.link?.absoluteString } == [
				"https://example.com/a",
				"https://example.org/b",
				"https://example.net/c",
			]
		)
	}
}
