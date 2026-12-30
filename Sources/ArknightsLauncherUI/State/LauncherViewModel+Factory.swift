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
				var cleanupError: (any Error)?
				do {
					if FileManager.default.fileExists(atPath: root.path) {
						try FileManager.default.removeItem(at: root)
					}
				} catch {
					cleanupError = error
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
				let model = LauncherViewModel(
					paths: paths,
					preferences: LauncherPreferencesStore(
						defaults: defaults, themeCacheURL: paths.themeCache),
					arguments: arguments
				)
				if let cleanupError {
					model.log.error(.app, "preview-cleanup-failed", error: cleanupError)
				}
				BundledResource.registerDisplayFonts(log: model.log)
				return model
			}
		#endif
		let paths = AppPaths.load()
		PreferencesMigrator().migrate(.standard)
		let model = LauncherViewModel(
			paths: paths,
			preferences: LauncherPreferencesStore(themeCacheURL: paths.themeCache),
			arguments: arguments,
			isOptionKeyPressed: NSEvent.modifierFlags.contains(.option)
		)
		BundledResource.registerDisplayFonts(log: model.log)
		return model
	}
}
