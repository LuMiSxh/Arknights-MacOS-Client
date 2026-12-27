// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsLauncherServices
import Foundation

extension LauncherViewModel {
	var canPresentDevDataImport: Bool {
		guard AppBuildProfile.current.isPackagedDevelopment else { return false }
		return inspectStableDataForDevImport() != nil
	}

	func inspectStableDataForDevImport() -> DevDataImportSummary? {
		let summary = DevDataImportService.inspect(
			stablePaths: DevDataImportService.stablePaths(),
			stableDefaults: UserDefaults(suiteName: AppPaths.stableBundleIdentifier),
			devPaths: paths,
			devDefaults: preferences.defaults
		)
		return summary.hasImportableData ? summary : nil
	}

	func pendingStartupDevDataImport() -> DevDataImportSummary? {
		guard AppBuildProfile.current.isPackagedDevelopment else { return nil }
		guard let summary = inspectStableDataForDevImport() else {
			// Nothing to offer on the first run, so later builds do not offer it either.
			recordDevDataImportHandled()
			return nil
		}
		guard
			DevDataImportService.shouldPromptOnLaunch(
				buildProfile: .current,
				devDefaults: preferences.defaults,
				summary: summary
			)
		else {
			return nil
		}
		return summary
	}

	func recordDevDataImportHandled() {
		DevDataImportService.recordPromptHandled(
			buildProfile: .current,
			devDefaults: preferences.defaults
		)
	}

	func importStableDataForDev(options: DevDataImportOptions) async throws {
		let result = try await DevDataImportService.importFromStable(
			lifecycle: lifecycle,
			stablePaths: DevDataImportService.stablePaths(),
			devPaths: paths,
			stableSuiteName: AppPaths.stableBundleIdentifier,
			devSuiteName: nil,
			options: options
		)
		if options.copyArtworkAndPlaytime {
			// The quit before the relaunch would write the old playtime over the imported file.
			arknights.playtimeStatistics.keepReplacedFile()
		}
		log.info(
			.settings, "dev-data-imported",
			[
				"preferences": "\(result.copiedPreferenceCount)",
				"linkedRegions": "\(result.linkedGameRegions.count)",
				"clonedRuntimes": "\(result.clonedRuntimes)",
				"clonedEnvironments": "\(result.clonedEnvironments)",
			]
		)
	}

	func relaunchApplication() {
		guard Bundle.main.bundleURL.pathExtension == "app" else { return }
		let bundlePath = Bundle.main.bundleURL.path
		let pid = ProcessInfo.processInfo.processIdentifier
		// AppKit ignores `NSApp.terminate(nil)` while an attached sheet is still dismissing.
		// Wait for all sheets to detach, spawn a tiny PID waiter that reopens the bundle once
		// this process exits, then terminate cleanly.
		Self.relaunchSheetWaiter.run { [log] in
			// Force-end any sheet still lingering after the timeout so termination succeeds.
			for window in NSApp?.windows ?? [] {
				if let sheet = window.attachedSheet {
					window.endSheet(sheet)
				}
			}
			Self.spawnRelaunchHelper(waitingForPID: pid, appBundlePath: bundlePath, log: log)
			NSApp?.terminate(nil)
		}
	}

	private static let relaunchSheetWaiter = SheetDetachWaiter()

	private static func spawnRelaunchHelper(
		waitingForPID pid: Int32, appBundlePath: String, log: LauncherLog
	) {
		let process = Process()
		process.executableURL = URL(filePath: "/bin/sh")
		process.arguments = [
			"-c",
			"while kill -0 \"$1\" 2>/dev/null; do sleep 0.05; done; /usr/bin/open \"$2\"",
			"_",
			String(pid),
			appBundlePath,
		]
		process.standardInput = FileHandle.nullDevice
		process.standardOutput = FileHandle.nullDevice
		process.standardError = FileHandle.nullDevice
		do {
			try process.run()
		} catch {
			log.error(.app, "relaunch-helper-failed", error: error)
		}
	}
}
