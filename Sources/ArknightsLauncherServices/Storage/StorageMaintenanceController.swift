// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsGameRuntime
import Foundation

/// Owns targeted cache cleanup and the Finder reveal actions for the app and logs.
@MainActor
package final class StorageMaintenanceController {
	package var onStorageOverviewChanged: (() -> Void)?

	private let lifecycle: LauncherLifecycleStore
	private let paths: AppPaths
	private let clearGalleryCache: @Sendable () async throws -> Void
	private let stopUnstoppedPrefix: @MainActor (URL) async throws -> Void
	private let log: LauncherLog
	private let regionProvider: @MainActor () -> GameRegion
	private let laneProvider: @MainActor () -> RuntimeLane

	package init(
		lifecycle: LauncherLifecycleStore,
		paths: AppPaths,
		clearGalleryCache: @escaping @Sendable () async throws -> Void,
		stopUnstoppedPrefix: @escaping @MainActor (URL) async throws -> Void,
		log: LauncherLog,
		regionProvider: @escaping @MainActor () -> GameRegion = { .global },
		laneProvider: (@MainActor () -> RuntimeLane)? = nil
	) {
		self.lifecycle = lifecycle
		self.paths = paths
		self.clearGalleryCache = clearGalleryCache
		self.stopUnstoppedPrefix = stopUnstoppedPrefix
		self.log = log
		self.regionProvider = regionProvider
		self.laneProvider = laneProvider ?? { paths.runtimeLane }
	}

	@concurrent
	private static func clearCaches(winePrefix: URL) async throws {
		try GameCacheCleaner.clear(winePrefix: winePrefix)
	}

	package func clearGameCache() {
		guard let lease = lifecycle.begin(.maintaining(.clearingCache)) else { return }
		let operationID = UUID()
		let region = regionProvider()
		let winePrefixes = RuntimeLane.allCases.map {
			paths.winePrefix(for: region, lane: $0)
		}
		Task { [weak self, lifecycle = self.lifecycle] in
			defer { lifecycle.end(lease) }
			guard let self else { return }
			// Also after a failure, because an earlier folder can already be cleared.
			defer { onStorageOverviewChanged?() }
			do {
				for winePrefix in winePrefixes {
					do {
						try await stopUnstoppedPrefix(winePrefix)
					} catch {
						presentCacheFailure(
							error, code: .runtimeSetupFailed, id: operationID, region: region)
						return
					}
					guard lifecycle.update(lease, to: .maintaining(.clearingCache)) else { return }
					try await Self.clearCaches(winePrefix: winePrefix)
				}
				log.info(.storage, "caches-cleared")
			} catch {
				presentCacheFailure(error, code: .localFileFailed, id: operationID, region: region)
			}
		}
	}

	@discardableResult
	package func retryCacheFailure(id: UUID) -> Bool {
		guard let failure = lifecycle.state.presentation.failure, failure.id == id else {
			return false
		}
		guard failure.context.operation == .cacheClearing else { return false }
		guard failure.context.region == regionProvider().supportRegion,
			lifecycle.activity == .idle
		else { return false }
		guard failure.actions.contains(.retry) else { return false }
		guard lifecycle.consumeFailure(id: id) != nil else { return false }
		log.info(
			.storage, "recovery-selected", ["action": "retry", "operation": "cache-clearing"])
		clearGameCache()
		return true
	}

	package func clearPresetGalleryCache() {
		guard let lease = lifecycle.begin(.maintaining(.clearingCache)) else { return }
		Task { [weak self, lifecycle = self.lifecycle] in
			defer { lifecycle.end(lease) }
			guard let self else { return }
			do {
				try await clearGalleryCache()
				onStorageOverviewChanged?()
				log.info(.storage, "gallery-caches-cleared")
			} catch {
				lifecycle.show(error)
			}
		}
	}

	package func revealApplication() {
		NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
	}

	/// Opens the application support folder, which holds settings, runtimes, and game environments.
	package func revealApplicationSupport() {
		let url = paths.applicationSupportRoot
		log.attempt(.storage, "support-folder-create") {
			try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
		}
		NSWorkspace.shared.open(url)
	}

	nonisolated static func logURLs(for paths: AppPaths) -> [URL] {
		[
			paths.launcherLogFile,
			paths.publisherLogFile(for: .yostar),
			paths.publisherLogFile(for: .hypergryph),
			paths.publisherLogFile(for: .gryphline),
			paths.unityLogFile,
			paths.chromiumLogFile,
		]
	}

	package func revealLogs() {
		let publisher = regionProvider().publisher
		let lane = laneProvider()
		Task { [log, paths] in
			await SDKLogCollector.collect(
				publisher: publisher, paths: paths, lane: lane, log: log)
			await log.prepare()
			NSWorkspace.shared.activateFileViewerSelecting(Self.logURLs(for: paths))
		}
	}

	/// Refreshes the collected publisher SDK logs before a diagnostics archive reads them.
	package func refreshSDKLogs() async {
		await SDKLogCollector.collect(
			publisher: regionProvider().publisher, paths: paths, lane: laneProvider(), log: log)
	}

	private func presentCacheFailure(
		_ error: any Error, code: SupportCode, id: UUID, region: GameRegion
	) {
		lifecycle.presentFailure(
			error,
			id: id,
			code: code,
			context: SupportContext(
				operation: .cacheClearing,
				region: region.supportRegion
			),
			canRepair: false,
			blocksGameLaunch: false
		)
	}
}
