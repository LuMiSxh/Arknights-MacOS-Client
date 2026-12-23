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

	var hasExistingDevImportState: Bool {
		DevDataImportService.hasExistingDevState(devDefaults: preferences.defaults)
	}

	func inspectStableDataForDevImport() -> DevDataImportSummary? {
		let summary = DevDataImportService.inspect(
			stablePaths: DevDataImportService.stablePaths(),
			stableDefaults: UserDefaults(suiteName: AppPaths.stableBundleIdentifier)
		)
		return summary.hasImportableData ? summary : nil
	}

	func pendingStartupDevDataImport() -> DevDataImportSummary? {
		guard AppBuildProfile.current.isPackagedDevelopment else { return nil }
		let summary = DevDataImportService.inspect(
			stablePaths: DevDataImportService.stablePaths(),
			stableDefaults: UserDefaults(suiteName: AppPaths.stableBundleIdentifier)
		)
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
			stablePaths: DevDataImportService.stablePaths(),
			devPaths: paths,
			stableSuiteName: AppPaths.stableBundleIdentifier,
			devSuiteName: nil,
			options: options
		)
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
		// Wait for all sheets to detach (with a short fallback), spawn a tiny PID waiter that
		// reopens the bundle once this process exits, then terminate cleanly.
		Task { @MainActor in
			await Self.waitForSheetsToDetach()
			Self.spawnRelaunchHelper(waitingForPID: pid, appBundlePath: bundlePath)
			NSApp?.terminate(nil)
		}
	}

	private static func waitForSheetsToDetach() async {
		guard NSApp?.windows.contains(where: { $0.attachedSheet != nil }) == true else { return }
		let deadline = ContinuousClock.now + .milliseconds(600)
		while NSApp?.windows.contains(where: { $0.attachedSheet != nil }) == true,
			ContinuousClock.now < deadline
		{
			do {
				try await Task.sleep(for: .milliseconds(30))
			} catch {
				return
			}
		}
		// Force-end any sheet still lingering past the animation window so termination succeeds.
		for window in NSApp?.windows ?? [] {
			if let sheet = window.attachedSheet {
				window.endSheet(sheet)
			}
		}
	}

	private static func spawnRelaunchHelper(waitingForPID pid: Int32, appBundlePath: String) {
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
			NSLog("ArknightsClient failed to start relaunch helper: \(error)")
		}
	}
}
