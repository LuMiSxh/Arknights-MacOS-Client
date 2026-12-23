// SPDX-License-Identifier: MPL-2.0

import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsCore

@Test
func buildProfileResolvesReleaseDevAndPreviewContracts() {
	let release = AppBuildProfile.resolve(infoDictionary: nil)
	#expect(release == .release)
	#expect(!release.isDevelopment)
	#expect(!release.isPackagedDevelopment)
	#expect(!release.showsDevelopmentBadge)
	#expect(release.allowsAutomaticUpdates)
	#expect(release.bundleIdentifier == AppPaths.stableBundleIdentifier)
	#expect(release.applicationDisplayName == "Arknights Client")

	let dev = AppBuildProfile.resolve(
		infoDictionary: [
			AppBuildProfile.infoPlistProfileKey: "dev",
			AppBuildProfile.infoPlistCommitKey: "87b206b3",
			AppBuildProfile.infoPlistBuildDateKey: "2026-12-23 12:00 UTC",
			"CFBundleVersion": "202612231200",
			"CFBundleShortVersionString": "1.0.9-dev.87b206b3",
		]
	)
	#expect(
		dev
			== .development(
				DevelopmentBuildInfo(
					commit: "87b206b3",
					buildDate: "2026-12-23 12:00 UTC",
					buildStamp: "87b206b3"
				)
			)
	)
	let devWithoutCommit = AppBuildProfile.resolve(
		infoDictionary: [
			AppBuildProfile.infoPlistProfileKey: "dev",
			"CFBundleVersion": "202612231200",
		]
	)
	#expect(
		devWithoutCommit
			== .development(
				DevelopmentBuildInfo(
					commit: nil,
					buildDate: nil,
					buildStamp: "202612231200"
				)
			)
	)
	#expect(dev.isDevelopment)
	#expect(dev.isPackagedDevelopment)
	#expect(dev.showsDevelopmentBadge)
	#expect(!dev.allowsAutomaticUpdates)
	#expect(dev.bundleIdentifier == AppPaths.developmentBundleIdentifier)
	#expect(dev.applicationDisplayName == "Arknights Client Dev")

	#if DEBUG
		let preview = AppBuildProfile.resolve(
			infoDictionary: [AppBuildProfile.infoPlistProfileKey: "dev"],
			arguments: ["ArknightsClient", "--developer-preview"]
		)
		#expect(preview == .preview)
		#expect(preview.isDevelopment)
		#expect(!preview.isPackagedDevelopment)
		#expect(preview.showsDevelopmentBadge)
		#expect(!preview.allowsAutomaticUpdates)
	#endif
}

@Test
func appPathsIsolatesSupportCacheAndLogsByBundleIdentifier() throws {
	let temporary = try TemporaryDirectory("AppPathsIsolation")
	defer { temporary.remove() }
	let root = temporary.url

	let stable = AppPaths(
		bundleIdentifier: AppPaths.stableBundleIdentifier,
		applicationSupportDirectory: root.appending(path: "Support"),
		cachesDirectory: root.appending(path: "Caches"),
		libraryDirectory: root.appending(path: "Library")
	)
	let dev = AppPaths(
		bundleIdentifier: AppPaths.developmentBundleIdentifier,
		applicationSupportDirectory: root.appending(path: "Support"),
		cachesDirectory: root.appending(path: "Caches"),
		libraryDirectory: root.appending(path: "Library")
	)

	#expect(stable.applicationSupportRoot.lastPathComponent == AppPaths.stableBundleIdentifier)
	#expect(dev.applicationSupportRoot.lastPathComponent == AppPaths.developmentBundleIdentifier)
	#expect(stable.applicationSupportRoot != dev.applicationSupportRoot)
	#expect(stable.themeCache != dev.themeCache)
	#expect(stable.logsDirectory != dev.logsDirectory)
}
