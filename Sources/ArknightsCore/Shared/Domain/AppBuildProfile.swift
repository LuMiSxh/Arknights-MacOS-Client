// SPDX-License-Identifier: MPL-2.0

import Foundation

/// Build metadata stamped into a development app bundle's `Info.plist` by `scripts/build_app.py`.
package struct DevelopmentBuildInfo: Equatable, Sendable {
	package let commit: String?
	package let buildDate: String?
	package let buildStamp: String

	package init(commit: String?, buildDate: String?, buildStamp: String) {
		self.commit = commit
		self.buildDate = buildDate
		self.buildStamp = buildStamp
	}
}

/// Identifies whether the running process is a release app, a packaged development build, or the
/// isolated developer simulator.
package enum AppBuildProfile: Equatable, Sendable {
	package static let infoPlistProfileKey = "LauncherBuildProfile"
	package static let infoPlistCommitKey = "LauncherBuildCommit"
	package static let infoPlistBuildDateKey = "LauncherBuildDate"
	package static let developmentProfileValue = "dev"

	case release
	case development(DevelopmentBuildInfo)
	case preview

	package static let current: AppBuildProfile = .resolve(
		bundle: .main,
		arguments: ProcessInfo.processInfo.arguments
	)

	/// Resolves the build profile from an app bundle's `Info.plist` and launch arguments.
	package static func resolve(
		bundle: Bundle,
		arguments: [String] = []
	) -> AppBuildProfile {
		resolve(infoDictionary: bundle.infoDictionary, arguments: arguments)
	}

	/// Pure resolver used by tests and `resolve(bundle:arguments:)`.
	package static func resolve(
		infoDictionary: [String: Any]?,
		arguments: [String] = []
	) -> AppBuildProfile {
		#if DEBUG
			if arguments.contains("--developer-preview") {
				return .preview
			}
		#endif
		let profile = (infoDictionary?[infoPlistProfileKey] as? String)?
			.trimmingCharacters(in: .whitespacesAndNewlines)
			.lowercased()
		guard profile == developmentProfileValue else {
			return .release
		}
		let commit = Self.nonEmptyString(infoDictionary?[infoPlistCommitKey])
		let buildDate = Self.nonEmptyString(infoDictionary?[infoPlistBuildDateKey])
		let bundleVersion = Self.nonEmptyString(infoDictionary?["CFBundleVersion"])
		let shortVersion = Self.nonEmptyString(infoDictionary?["CFBundleShortVersionString"])
		// Prefer commit so local rebuilds on the same revision do not re-trigger the dev import sheet.
		let buildStamp = commit ?? bundleVersion ?? shortVersion ?? "dev"
		return .development(
			DevelopmentBuildInfo(
				commit: commit,
				buildDate: buildDate,
				buildStamp: buildStamp
			)
		)
	}

	/// True for both packaged development builds (`just app run`, `just dev`) and `just preview`.
	package var isDevelopment: Bool {
		switch self {
		case .release: false
		case .development, .preview: true
		}
	}

	/// True only for packaged `Arknights Client Dev.app` builds, never for `--developer-preview`.
	package var isPackagedDevelopment: Bool {
		if case .development = self { return true }
		return false
	}

	package var showsDevelopmentBadge: Bool { isDevelopment }

	/// Development builds never query or apply Sparkle updates from the release appcast.
	package var allowsAutomaticUpdates: Bool { !isDevelopment }

	package var developmentInfo: DevelopmentBuildInfo? {
		if case .development(let info) = self { return info }
		return nil
	}

	package var applicationDisplayName: String {
		isDevelopment ? "Arknights Client Dev" : "Arknights Client"
	}

	package var bundleIdentifier: String {
		isPackagedDevelopment
			? AppPaths.developmentBundleIdentifier
			: AppPaths.stableBundleIdentifier
	}

	private static func nonEmptyString(_ value: Any?) -> String? {
		guard let text = value as? String else { return nil }
		let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
		return trimmed.isEmpty ? nil : trimmed
	}
}
