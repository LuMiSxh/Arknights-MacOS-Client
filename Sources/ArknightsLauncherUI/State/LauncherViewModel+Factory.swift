// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import Foundation

extension LauncherViewModel {
	/// Builds the launcher's model for the app entry point. A developer preview clears a
	/// fixed preference store on every start, so previews never accumulate domains or temp
	/// folders.
	package static func makeDefault() -> LauncherViewModel {
		let arguments = ProcessInfo.processInfo.arguments
		#if DEBUG
			if DeveloperSimulationState.isPreviewArgument(arguments) {
				let suiteName = "com.lumisxh.arknights-client.preview"
				let root = FileManager.default.temporaryDirectory.appending(
					path: "ArknightsClientPreview",
					directoryHint: .isDirectory
				)
				do {
					if FileManager.default.fileExists(atPath: root.path) {
						try FileManager.default.removeItem(at: root)
					}
				} catch {
					NSLog("ArknightsClient could not clear the previous preview data: \(error)")
				}
				let paths = AppPaths(
					applicationSupportDirectory: root.appending(path: "Support"),
					cachesDirectory: root.appending(path: "Caches"),
					libraryDirectory: root.appending(path: "Library")
				)
				guard let defaults = UserDefaults(suiteName: suiteName) else {
					fatalError("UserDefaults rejected the preview suite name \(suiteName)")
				}
				defaults.removePersistentDomain(forName: suiteName)
				return LauncherViewModel(
					paths: paths,
					preferences: LauncherPreferencesStore(
						defaults: defaults, themeCacheURL: paths.themeCache),
					arguments: arguments
				)
			}
		#endif
		let paths = AppPaths()
		PreferencesMigrator().migrate(.standard, themeCacheURL: paths.themeCache)
		return LauncherViewModel(
			paths: paths,
			preferences: LauncherPreferencesStore(themeCacheURL: paths.themeCache),
			arguments: arguments,
			isOptionKeyPressed: NSEvent.modifierFlags.contains(.option)
		)
	}
}
