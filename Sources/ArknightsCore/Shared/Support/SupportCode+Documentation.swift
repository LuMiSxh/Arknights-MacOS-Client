// SPDX-License-Identifier: MPL-2.0

import Foundation

extension SupportCode {
	private static let recoveryMarker = "<!-- recovery-start -->"
	private static let legacyRecoveryHeading = "## What you can do"

	package func bundledTroubleshootingMarkdown(
		bundle: Bundle? = nil,
		preferredLanguages: [String] = Bundle.main.preferredLocalizations
	) -> String? {
		do {
			let source = try loadLocalizedArticle(
				bundle: bundle,
				preferredLanguages: preferredLanguages
			)
			guard let content = Self.extractRecoverySection(from: source) else {
				assertionFailure("Troubleshooting page for \(rawValue) has no recovery section")
				return nil
			}
			return Self.resolveDocumentationLinks(in: content)
		} catch {
			assertionFailure("Could not read troubleshooting page for \(rawValue): \(error)")
			return nil
		}
	}

	/// Extracts the user-facing recovery section starting after `<!-- recovery-start -->`,
	/// falling back to the legacy English `## What you can do` heading.
	static func extractRecoverySection(from source: String) -> String? {
		if let markerRange = source.range(of: recoveryMarker) {
			let remainder = source[markerRange.upperBound...]
				.trimmingCharacters(in: .newlines)
			return remainder.isEmpty ? nil : remainder
		}
		guard let headingRange = source.range(of: legacyRecoveryHeading) else {
			return nil
		}
		return String(source[headingRange.lowerBound...])
	}

	private func loadLocalizedArticle(
		bundle: Bundle?,
		preferredLanguages: [String]
	) throws -> String {
		let fileName = "\(rawValue.lowercased()).md"
		for language in preferredLanguages {
			for candidate in LauncherLocalization.languageFallbackChain(for: language)
			where candidate != "en" {
				let localized = BundledResource.supportArticles.file("\(candidate)/\(fileName)")
				do {
					return try localized.text(in: bundle)
				} catch BundledResourceError.missing {
					continue
				}
			}
		}
		let english = BundledResource.supportArticles.file(fileName)
		return try loadArticle(english, bundle: bundle)
	}

	private func loadArticle(_ article: BundledResource, bundle: Bundle?) throws -> String {
		do {
			return try article.text(in: bundle)
		} catch BundledResourceError.missing {
			guard let url = developmentArticleURL() else {
				throw BundledResourceError.missing(path: article.path)
			}
			return try String(contentsOf: url, encoding: .utf8)
		}
	}

	private func developmentArticleURL() -> URL? {
		#if DEBUG
			let sourceFile = URL(filePath: #filePath)
			let root = (0..<5).reduce(sourceFile) { url, _ in
				url.deletingLastPathComponent()
			}
			return root.appending(path: "docs/help/errors/\(rawValue.lowercased()).md")
		#else
			return nil
		#endif
	}

	private static func resolveDocumentationLinks(in markdown: String) -> String {
		let expression = #/\]\(((?![A-Za-z][A-Za-z0-9+.-]*:|#)[^)]+)\)/#
		var output = markdown
		for match in markdown.matches(of: expression).reversed() {
			let target = String(match.output.1)
			guard let url = documentationURL(for: target) else { continue }
			output.replaceSubrange(match.range, with: "](\(url.absoluteString))")
		}
		return output
	}

	private static func documentationURL(for target: String) -> URL? {
		let articleRoot = SupportLinks.documentationRoot.appending(
			path: "help/errors",
			directoryHint: .isDirectory
		)
		guard let resolved = URL(string: target, relativeTo: articleRoot)?.absoluteURL.standardized,
			var components = URLComponents(url: resolved, resolvingAgainstBaseURL: false),
			components.path.lowercased().hasSuffix(".md")
		else {
			return nil
		}
		if components.path.lowercased().hasSuffix("/readme.md") {
			components.path.removeLast("README.md".count)
		} else {
			components.path.removeLast(3)
		}
		if !components.path.hasSuffix("/") {
			components.path.append("/")
		}
		return components.url
	}
}
