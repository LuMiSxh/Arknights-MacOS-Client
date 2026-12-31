// SPDX-License-Identifier: MPL-2.0

import Foundation

nonisolated enum MarkdownBlock: Equatable, Sendable {
	enum ListMarker: Equatable, Sendable {
		case bullet
		case number(Int)
	}

	case heading(level: Int, AttributedString)
	case paragraph(AttributedString)
	/// `marker` is nil for the later blocks of an item. `depth` is 1 in a top-level list.
	case listItem(marker: ListMarker?, depth: Int, AttributedString)
	case table([[AttributedString]])
	case code(String)
	/// Text that is not Markdown. Its links are set by `MarkdownParser.linkifiedPlainText`.
	case plainText(AttributedString)
	case divider
}

/// Turns the output of Foundation's Markdown parser into the blocks that `MarkdownDocument` draws.
nonisolated struct MarkdownParser: Sendable {
	let source: String

	var blocks: [MarkdownBlock] {
		var document: AttributedString
		do {
			document = try AttributedString(
				markdown: Self.foundationMarkdown(from: source),
				options: .init(interpretedSyntax: .full)
			)
		} catch {
			return [.paragraph(AttributedString(source))]
		}
		Self.removeUnsafeLinks(from: &document)

		var builder = MarkdownBlockBuilder()
		for (intent, range) in document.runs[\.presentationIntent] {
			builder.append(Self.text(of: document[range]), in: intent?.components ?? [])
		}
		return builder.blocks
	}

	// Foundation reads neither YAML front matter nor GitHub alert markers such as `> [!NOTE]`.
	private static func foundationMarkdown(from source: String) -> String {
		var lines = source.components(separatedBy: .newlines)
		if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") {
			lines.removeSubrange(...end)
		}
		return lines.map { line in
			guard line.hasPrefix("> [!"), line.hasSuffix("]") else { return line }
			return "> **\(line.dropFirst(4).dropLast().capitalized)**\n>"
		}
		.joined(separator: "\n")
	}

	// Foundation turns a single line break into a space. Announcements and release notes rely on it.
	private static func text(of block: AttributedSubstring) -> AttributedString {
		var text = AttributedString()
		for run in block.runs {
			let isLineBreak = run.inlinePresentationIntent?.contains(.softBreak) == true
			text += isLineBreak ? AttributedString("\n") : AttributedString(block[run.range])
		}
		text.presentationIntent = nil
		return text
	}

	// Announcements and release notes come from the network, so only https links stay clickable.
	private static func removeUnsafeLinks(from document: inout AttributedString) {
		let unsafeRanges = document.runs[\.link].compactMap { link, range in
			guard let link else { return nil as Range<AttributedString.Index>? }
			return isSafeLink(link) ? nil : range
		}
		for range in unsafeRanges {
			document[range].link = nil
		}
	}

	private static func isSafeLink(_ url: URL) -> Bool {
		url.scheme?.lowercased() == "https" && !(url.host ?? "").isEmpty
	}

	/// Links the https addresses in plain text. The text itself is unchanged.
	static func linkifiedPlainText(_ source: String) -> AttributedString {
		var result = AttributedString(source)
		let detector: NSDataDetector
		do {
			detector = try NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
		} catch {
			return result
		}
		let matches = detector.matches(
			in: source, range: NSRange(source.startIndex..<source.endIndex, in: source)
		)
		for match in matches {
			// The detector also reports bare domains such as example.com, so the source must say https.
			guard let url = match.url, isSafeLink(url),
				let stringRange = Range(match.range, in: source),
				source[stringRange].lowercased().hasPrefix("https://"),
				let attributedRange = Range(stringRange, in: result)
			else { continue }
			result[attributedRange].link = url
		}
		return result
	}
}

private nonisolated struct MarkdownBlockBuilder {
	private(set) var blocks: [MarkdownBlock] = []
	private var startedItems: Set<Int> = []
	private var openTable: Int?

	/// `components` runs from the innermost block outwards, for example cell, row, table.
	mutating func append(
		_ text: AttributedString, in components: [PresentationIntent.IntentType]
	) {
		let markers = startItems(in: components)
		switch components.first?.kind {
		case .header(let level):
			appendMarkerLines(markers)
			blocks.append(.heading(level: level, text))
		case .codeBlock:
			appendMarkerLines(markers)
			blocks.append(.code(String(text.characters).trimmingCharacters(in: .newlines)))
		case .thematicBreak:
			blocks.append(.divider)
		case .tableCell(let column):
			appendMarkerLines(markers)
			appendCell(text, column: column, in: components)
		default:
			guard let marker = markers.last else {
				blocks.append(.paragraph(text))
				return
			}
			appendMarkerLines(markers.dropLast())
			blocks.append(.listItem(marker: marker, depth: markers.count, text))
		}
	}

	/// Returns one entry per list item around a block, outermost first. The entry is nil when an
	/// earlier block already showed the marker.
	private mutating func startItems(
		in components: [PresentationIntent.IntentType]
	) -> [MarkdownBlock.ListMarker?] {
		var markers: [MarkdownBlock.ListMarker?] = []
		for (item, list) in zip(components, components.dropFirst()).reversed() {
			guard case .listItem(let ordinal) = item.kind else { continue }
			let marker: MarkdownBlock.ListMarker =
				list.kind == .orderedList ? .number(ordinal) : .bullet
			markers.append(startedItems.insert(item.identity).inserted ? marker : nil)
		}
		return markers
	}

	// Only text shares a line with its marker. An item that starts with another block, such as code
	// or a nested list, gets a line with the marker alone.
	private mutating func appendMarkerLines(_ markers: some Sequence<MarkdownBlock.ListMarker?>) {
		for (index, marker) in markers.enumerated() where marker != nil {
			blocks.append(.listItem(marker: marker, depth: index + 1, AttributedString()))
		}
	}

	// Foundation reports no run for an empty cell or row, so this fills both in.
	private mutating func appendCell(
		_ text: AttributedString, column: Int, in components: [PresentationIntent.IntentType]
	) {
		guard components.count >= 3, case .table(let columns) = components[2].kind,
			columns.indices.contains(column)
		else { return }
		if openTable != components[2].identity {
			openTable = components[2].identity
			blocks.append(.table([]))
		}
		guard case .table(var rows) = blocks.popLast() else { return }
		// Foundation counts the header as row 0.
		let row = if case .tableRow(let index) = components[1].kind { index } else { 0 }
		while rows.count <= row {
			rows.append(Array(repeating: AttributedString(), count: columns.count))
		}
		rows[row][column] = text
		blocks.append(.table(rows))
	}
}
