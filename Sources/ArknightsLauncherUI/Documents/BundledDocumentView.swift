// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import SwiftUI

enum BundledDocument: String, Identifiable {
	case changelog
	case projectLicense
	case thirdPartyNotices

	var id: String { rawValue }

	var title: LocalizedStringResource {
		switch self {
		case .changelog: "Changelog"
		case .projectLicense: "MPL-2.0 License"
		case .thirdPartyNotices: "Third-Party Notices"
		}
	}

	nonisolated var resource: BundledResource {
		switch self {
		case .changelog: .changelog
		case .projectLicense: .projectLicense
		case .thirdPartyNotices: .thirdPartyNotices
		}
	}

	func loadAndParse(bundle: Bundle? = nil) async throws -> ParsedMarkdownDocument {
		try await Self.readAndParse(self, bundle: bundle)
	}

	// Reading and parsing run on the concurrent executor, so the main actor only awaits the result.
	@concurrent
	private static func readAndParse(
		_ document: BundledDocument,
		bundle: Bundle?
	) async throws -> ParsedMarkdownDocument {
		// The license files are plain text. A Markdown parser would turn their underlines
		// and asterisk boxes into headings and lists.
		switch document {
		case .projectLicense, .thirdPartyNotices:
			try ParsedMarkdownDocument(blocks: [
				.plainText(MarkdownParser.linkifiedPlainText(document.resource.text(in: bundle)))
			])
		case .changelog:
			try ParsedMarkdownDocument(source: document.resource.text(in: bundle))
		}
	}
}

nonisolated struct ParsedMarkdownDocument: Sendable {
	let blocks: [MarkdownBlock]
	let tableColumnWidths: [[CGFloat]?]

	init(source: String) {
		self.init(blocks: MarkdownParser(source: source).blocks)
	}

	// Parsing is CPU work, so callers await it on the concurrent executor, off the main actor.
	@concurrent
	static func parse(source: String) async -> ParsedMarkdownDocument {
		ParsedMarkdownDocument(source: source)
	}

	init(blocks: [MarkdownBlock]) {
		self.blocks = blocks
		tableColumnWidths = blocks.map { block in
			guard case .table(let rows) = block else { return nil }
			return Self.widths(for: rows)
		}
	}

	private static func widths(for rows: [[AttributedString]]) -> [CGFloat] {
		let columnCount = rows.map(\.count).max() ?? 0
		return (0..<columnCount).map { columnIndex in
			let longestCell =
				rows
				.compactMap { row in row.indices.contains(columnIndex) ? row[columnIndex] : nil }
				.map { $0.characters.count }
				.max() ?? 0
			return min(max(CGFloat(longestCell) * 7.5 + 24, 112), 320)
		}
	}
}

private enum BundledDocumentLoadState {
	case loading
	case loaded(ParsedMarkdownDocument)
	case failed
}

struct BundledDocumentView: View {
	let document: BundledDocument
	let accentColor: Color

	@State private var loadState = BundledDocumentLoadState.loading
	@Environment(\.dismiss) private var dismiss

	var body: some View {
		ThemedModalView(
			title: document.title,

			width: LauncherTokens.Layout.modalWidth,
			height: LauncherTokens.Layout.documentModalHeight
		) {
			switch loadState {
			case .loading:
				ProgressView()
					.controlSize(.regular)
					.frame(maxWidth: .infinity, minHeight: 180)
					.accessibilityLabel(Text("Loading document"))
			case .loaded(let parsedDocument):
				MarkdownDocument(parsed: parsedDocument)
					.textSelection(.enabled)
			case .failed:
				DocumentLoadErrorView()
			}
		} actions: {
			FloatingDoneButton {
				dismiss()
			}
		}
		.onExitCommand(perform: dismiss.callAsFunction)
		.launcherTheme(accent: accentColor)
		.task(id: document) {
			loadState = .loading
			do {
				let parsedDocument = try await document.loadAndParse()
				guard !Task.isCancelled else { return }
				loadState = .loaded(parsedDocument)
			} catch is CancellationError {
				return
			} catch {
				guard !Task.isCancelled else { return }
				loadState = .failed
			}
		}
	}
}

private struct DocumentLoadErrorView: View {
	var body: some View {
		ContentUnavailableView {
			Label(
				"Document unavailable",
				systemImage: "doc.badge.exclamationmark")
		} description: {
			Text("This document is unavailable in the current build.")
		}
		.frame(maxWidth: .infinity, minHeight: 180)
		.pointerStyle(.default)
	}
}

struct MarkdownDocument: View {
	enum Style {
		case document
		case compact
	}

	@Environment(\.launcherTheme) private var theme
	private let initialDocument: ParsedMarkdownDocument?
	private let source: String?
	private let style: Style
	@State private var loadedDocument: ParsedMarkdownDocument?

	init(source: String, style: Style = .document) {
		initialDocument = nil
		self.source = source
		self.style = style
	}

	init(parsed: ParsedMarkdownDocument, style: Style = .document) {
		initialDocument = parsed
		source = nil
		self.style = style
	}

	var body: some View {
		Group {
			if let document = initialDocument ?? loadedDocument {
				LazyVStack(alignment: .leading, spacing: LauncherTokens.Spacing.content) {
					ForEach(document.blocks.indices, id: \.self) { index in
						MarkdownBlockView(
							block: document.blocks[index],
							columnWidths: document.tableColumnWidths[index] ?? [],
							style: style
						)
					}
				}
			} else {
				ProgressView()
					.controlSize(.regular)
					.frame(maxWidth: .infinity, minHeight: 80)
					.accessibilityLabel(Text("Loading document"))
			}
		}
		.tint(theme.accentInk)
		.pointerStyle(.default)
		.task(id: source) {
			guard let source else { return }
			loadedDocument = nil
			let document = await ParsedMarkdownDocument.parse(source: source)
			guard !Task.isCancelled else { return }
			loadedDocument = document
		}
	}
}

private struct MarkdownBlockView: View {
	@Environment(\.launcherTheme) private var theme
	let block: MarkdownBlock
	let columnWidths: [CGFloat]
	let style: MarkdownDocument.Style

	@ViewBuilder
	var body: some View {
		switch block {
		case .heading(let level, let text):
			Text(text)
				.font(headingFont(level: level))
				.foregroundStyle(style == .compact ? theme.textSecondary : theme.textPrimary)
				.padding(
					.top,
					level == 1 ? 0 : (style == .compact ? LauncherTokens.Spacing.control : 12)
				)
				.accessibilityHeading(level == 1 ? .h1 : level == 2 ? .h2 : .h3)
		case .paragraph(let text):
			Text(text)
				.font(.body)
				.lineSpacing(4)
		case .listItem(let marker, let depth, let text):
			HStack(alignment: .firstTextBaseline, spacing: LauncherTokens.Spacing.control) {
				listMarker(marker)
				Text(text)
			}
			.padding(.leading, LauncherTokens.Spacing.control * CGFloat(depth))
		case .table(let rows):
			MarkdownTable(rows: rows, columnWidths: columnWidths)
				.padding(.vertical, LauncherTokens.Spacing.compact)
		case .code(let source):
			monospacedBlock(Text(source))
		case .plainText(let text):
			monospacedBlock(Text(text))
		case .divider:
			Divider().padding(.vertical, LauncherTokens.Spacing.compact)
		}
	}

	private func monospacedBlock(_ text: Text) -> some View {
		text
			.font(.system(.callout, design: .monospaced))
			// "zxx" means no language. Otherwise macOS adds a hyphen where a long address or command wraps.
			.typesettingLanguage(Locale.Language(identifier: "zxx"))
			.padding(LauncherTokens.Spacing.content)
			.frame(maxWidth: .infinity, alignment: .leading)
			.background(
				theme.controlFill, in: .rect(cornerRadius: LauncherTokens.Radius.control))
	}

	@ViewBuilder
	private func listMarker(_ marker: MarkdownBlock.ListMarker?) -> some View {
		switch marker {
		case .bullet?:
			Circle()
				.fill(theme.accentFill)
				.frame(width: 4, height: 4)
		case .number(let number)?:
			Text(verbatim: "\(number).")
				.foregroundStyle(theme.accentInk)
				.monospacedDigit()
		case nil:
			Color.clear.frame(width: 4, height: 4)
		}
	}

	private func headingFont(level: Int) -> Font {
		if style == .compact {
			return level <= 2
				? LauncherTokens.Typography.sectionLabel
				: .subheadline.weight(.semibold)
		}
		switch level {
		case 1: return .title.weight(.medium)
		case 2: return .title2.weight(.medium)
		default: return .headline
		}
	}
}

private struct MarkdownTable: View {
	@Environment(\.launcherTheme) private var theme
	let rows: [[AttributedString]]
	let columnWidths: [CGFloat]

	var body: some View {
		ScrollView(.horizontal) {
			VStack(alignment: .leading, spacing: 0) {
				ForEach(Array(rows.enumerated()), id: \.offset) { entry in
					HStack(alignment: .top, spacing: 0) {
						ForEach(entry.element.indices, id: \.self) { columnIndex in
							MarkdownTableCell(
								text: entry.element[columnIndex],
								width: columnWidths[columnIndex],
								isHeader: entry.offset == 0
							)
						}
					}
					.overlay(alignment: .bottom) { SettingsHairline() }
				}
			}
			.overlay {
				RoundedRectangle(cornerRadius: LauncherTokens.Radius.control)
					.stroke(theme.hairline, lineWidth: 1)
			}
			.clipShape(.rect(cornerRadius: LauncherTokens.Radius.control))
		}
		.scrollIndicators(.visible)
	}

}

private struct MarkdownTableCell: View {
	@Environment(\.launcherTheme) private var theme
	let text: AttributedString
	let width: CGFloat
	let isHeader: Bool

	private var font: Font {
		isHeader ? .callout.weight(.medium) : .callout
	}

	private var fill: Color {
		guard isHeader else { return Color.clear }
		return theme.controlFill
	}

	var body: some View {
		Text(text)
			.font(font)
			.frame(width: width, alignment: .leading)
			.padding(LauncherTokens.Spacing.control)
			.background(fill)
			.overlay(alignment: .trailing) { Divider() }
	}
}
