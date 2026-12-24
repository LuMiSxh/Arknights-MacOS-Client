// SPDX-License-Identifier: MPL-2.0

import Foundation

/// A user-selectable launcher language. Explicit languages always display their native autonym
/// so users can always recognize and switch back from any locale.
package enum AppLanguageOption: Equatable, Hashable, Sendable, Identifiable {
	case system
	case language(code: String)

	package static let pseudoLocaleCode = "en-XA"

	package var id: String {
		switch self {
		case .system: "system"
		case .language(let code): code
		}
	}

	/// Native display name that never changes with the current UI language.
	package var nativeDisplayName: String {
		switch self {
		case .system:
			return LauncherLocalization.string("System Default")
		case .language(let code):
			return Self.autonym(for: code)
		}
	}

	/// Resolves the autonym for a BCP-47 language code.
	package static func autonym(for code: String) -> String {
		switch code {
		case "en": "English"
		case "zh-Hans": "简体中文"
		case "zh-Hant": "繁體中文"
		case "ja": "日本語"
		case "ko": "한국어"
		case pseudoLocaleCode: "Pseudolocalized (en-XA)"
		default:
			Locale(identifier: code).localizedString(forIdentifier: code)?
				.localizedCapitalized ?? code
		}
	}

	/// Discovers all compiled `.lproj` languages available in `bundle`, keeping English first.
	package static func availableOptions(
		in bundle: Bundle = LauncherLocalization.bundle,
		includePseudolocalization: Bool = AppBuildProfile.current.isDevelopment
	) -> [AppLanguageOption] {
		let discovered = LauncherLocalization.availableLanguageCodes(
			in: bundle,
			includePseudolocalization: includePseudolocalization
		)
		let codes = discovered.isEmpty ? ["en"] : discovered
		return [.system] + codes.map { .language(code: $0) }
	}
}

/// Manages `AppleLanguages` persistence for the in-app Language picker.
///
/// Reads from the app's persistent domain rather than `UserDefaults.stringArray(forKey:)` because
/// `AppleLanguages` always exists in `NSGlobalDomain`, which would otherwise mask `.system`.
@MainActor
package struct AppLanguageController {
	package static let appleLanguagesKey = "AppleLanguages"

	package let defaults: UserDefaults
	package let domainName: String
	package let launchSelection: AppLanguageOption

	package init(
		defaults: UserDefaults = .standard,
		domainName: String = Bundle.main.bundleIdentifier ?? AppPaths.bundleIdentifier
	) {
		self.defaults = defaults
		self.domainName = domainName
		launchSelection = Self.readSelection(from: defaults, domainName: domainName)
	}

	package var selectedOption: AppLanguageOption {
		Self.readSelection(from: defaults, domainName: domainName)
	}

	package var requiresRelaunch: Bool {
		selectedOption != launchSelection
	}

	package func select(_ option: AppLanguageOption) {
		switch option {
		case .system:
			defaults.removeObject(forKey: Self.appleLanguagesKey)
		case .language(let code):
			defaults.set([code], forKey: Self.appleLanguagesKey)
		}
	}

	package static func readSelection(
		from defaults: UserDefaults,
		domainName: String = Bundle.main.bundleIdentifier ?? AppPaths.bundleIdentifier
	) -> AppLanguageOption {
		guard
			let domain = defaults.persistentDomain(forName: domainName),
			let languages = domain[appleLanguagesKey] as? [String],
			let primary = languages.first?.trimmingCharacters(in: .whitespacesAndNewlines),
			!primary.isEmpty
		else {
			return .system
		}
		return .language(code: primary)
	}
}

/// Central bundle resolution and lookup helpers for localized strings and resources.
package enum LauncherLocalization {
	/// Bundle holding the compiled `.lproj` localization tables.
	///
	/// Packaged `.app` bundles stage `.lproj` directories in `Bundle.main` (`Contents/Resources`).
	/// `just preview` stages them beside the debug binary in `Bundle.main`. Tests fall back to
	/// `AppResourceBundle.bundle`.
	package static var bundle: Bundle {
		if hasCompiledLocalizations(in: .main) {
			return .main
		}
		return AppResourceBundle.bundle
	}

	/// Lists compiled `.lproj` language codes in `bundle`, sorted with English first.
	package static func availableLanguageCodes(
		in bundle: Bundle = LauncherLocalization.bundle,
		includePseudolocalization: Bool = AppBuildProfile.current.isDevelopment
	) -> [String] {
		let raw = bundle.localizations.filter { code in
			guard code != "Base" else { return false }
			if code == AppLanguageOption.pseudoLocaleCode && !includePseudolocalization {
				return false
			}
			return bundle.path(forResource: code, ofType: "lproj") != nil
		}
		let unique = Array(Set(raw))
		return unique.sorted { lhs, rhs in
			if lhs == "en" { return true }
			if rhs == "en" { return false }
			if lhs == AppLanguageOption.pseudoLocaleCode { return false }
			if rhs == AppLanguageOption.pseudoLocaleCode { return true }
			return lhs.localizedStandardCompare(rhs) == .orderedAscending
		}
	}

	/// Expands a BCP-47 tag (e.g. `zh-Hans-CN`) into progressively broader fallback candidates.
	package static func languageFallbackChain(for tag: String) -> [String] {
		let normalized = tag.replacingOccurrences(of: "_", with: "-")
		var candidates: [String] = [normalized]
		let parts = normalized.split(separator: "-")
		if parts.count >= 2 {
			candidates.append("\(parts[0])-\(parts[1])")
		}
		if let base = parts.first, String(base) != normalized {
			candidates.append(String(base))
		}
		var seen: Set<String> = []
		return candidates.filter { seen.insert($0).inserted }
	}

	/// Looks up a localized string from `bundle`, falling back cleanly to English when absent.
	package static func string(
		_ key: String.LocalizationValue,
		table: String? = nil,
		bundle: Bundle = LauncherLocalization.bundle,
		comment: StaticString? = nil
	) -> String {
		String(localized: key, table: table, bundle: bundle, comment: comment)
	}

	private static func hasCompiledLocalizations(in bundle: Bundle) -> Bool {
		bundle.path(forResource: "en", ofType: "lproj") != nil
	}
}
