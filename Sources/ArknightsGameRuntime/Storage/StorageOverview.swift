// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

/// A user-visible storage bucket. The runtime is global; prefix storage is shared by publisher family.
enum StorageCategory: Hashable, Identifiable, Sendable {
	case game(GameRegion)
	case endfieldGame(EndfieldServer)
	case winePrefix
	case endfieldWinePrefix
	case compatibilityRuntime
	case dxmtCache
	case browserCache
	case galleryCache
	case logs

	var id: String {
		switch self {
		case .game(let region): "game." + region.rawValue
		case .endfieldGame(let server): "endfield-game." + server.rawValue
		case .winePrefix: "wine-prefix"
		case .endfieldWinePrefix: "endfield-wine-prefix"
		case .compatibilityRuntime: "compatibility-runtime"
		case .dxmtCache: "dxmt-cache"
		case .browserCache: "browser-cache"
		case .galleryCache: "gallery-cache"
		case .logs: "logs"
		}
	}
}

/// One or more paths owned by a storage bucket. Browser caches have one directory per Wine user.
struct StorageLocation: Equatable, Sendable {
	let category: StorageCategory
	let urls: [URL]
}

struct StorageUsage: Equatable, Identifiable, Sendable {
	let location: StorageLocation
	let byteCount: Int64?
	let exists: Bool

	var id: String { location.category.id }
}

struct StorageOverviewContext: Equatable, Sendable {
	package let region: GameRegion
	let persistedInstallDirectories: [GameRegion: URL]
	let endfieldServer: EndfieldServer
	let persistedEndfieldInstallDirectories: [EndfieldServer: URL]

	init(
		region: GameRegion,
		persistedInstallDirectories: [GameRegion: URL],
		endfieldServer: EndfieldServer = .global,
		persistedEndfieldInstallDirectories: [EndfieldServer: URL] = [:]
	) {
		self.region = region
		self.persistedInstallDirectories = persistedInstallDirectories
		self.endfieldServer = endfieldServer
		self.persistedEndfieldInstallDirectories = persistedEndfieldInstallDirectories
	}
}

enum StorageOverviewResolver {
	@MainActor
	static func context(
		preferences: LauncherPreferencesStore,
		region: GameRegion,
		endfieldServer: EndfieldServer = .global
	) -> StorageOverviewContext {
		StorageOverviewContext(
			region: region,
			persistedInstallDirectories: preferences.persistedInstallDirectories(),
			endfieldServer: endfieldServer,
			persistedEndfieldInstallDirectories: preferences.persistedEndfieldInstallDirectories()
		)
	}

	static func locations(
		paths: AppPaths,
		context: StorageOverviewContext,
		fileManager: FileManager = .default
	) throws -> [StorageLocation] {
		let games = GameRegion.allCases.map { region in
			StorageLocation(
				category: .game(region),
				urls: [
					context.persistedInstallDirectories[region] ?? paths.gameInstall(for: region)
				]
			)
		}
		let endfieldGames = EndfieldServer.allCases.map { server in
			StorageLocation(
				category: .endfieldGame(server),
				urls: [
					context.persistedEndfieldInstallDirectories[server]
						?? paths.endfieldGameInstall(for: server)
				]
			)
		}
		let browserCaches = try RuntimeLane.allCases.flatMap { lane in
			try paths.browserCacheDirectories(
				for: context.region, lane: lane, fileManager: fileManager)
		}

		return games + endfieldGames + [
			StorageLocation(
				category: .winePrefix,
				urls: RuntimeLane.allCases.map {
					paths.winePrefix(for: context.region, lane: $0)
				}
			),
			StorageLocation(
				category: .endfieldWinePrefix,
				urls: [paths.endfieldWinePrefix(for: context.endfieldServer, lane: .arm)]
			),
			StorageLocation(
				category: .compatibilityRuntime,
				urls: [paths.runtimeRoot, paths.runtimeDownloadsDirectory]
			),
			StorageLocation(
				category: .dxmtCache,
				urls: RuntimeLane.allCases.map {
					paths.dxmtCache(for: context.region, lane: $0)
				}
			),
			StorageLocation(category: .browserCache, urls: browserCaches),
			StorageLocation(category: .galleryCache, urls: [paths.presetGalleryCache]),
			StorageLocation(category: .logs, urls: [paths.logsDirectory]),
		]
	}

	static func placeholderLocations() -> [StorageLocation] {
		let games = GameRegion.allCases.map {
			StorageLocation(category: .game($0), urls: [])
		}
		let endfieldGames = EndfieldServer.allCases.map {
			StorageLocation(category: .endfieldGame($0), urls: [])
		}
		return games + endfieldGames + [
			StorageLocation(category: .winePrefix, urls: []),
			StorageLocation(category: .endfieldWinePrefix, urls: []),
			StorageLocation(category: .compatibilityRuntime, urls: []),
			StorageLocation(category: .dxmtCache, urls: []),
			StorageLocation(category: .browserCache, urls: []),
			StorageLocation(category: .galleryCache, urls: []),
			StorageLocation(category: .logs, urls: []),
		]
	}
}

enum StorageSizeCalculator {
	static func measure(
		_ locations: [StorageLocation],
		fileManager: FileManager = .default
	) throws -> [StorageUsage] {
		try locations.map { location in
			try Task.checkCancellation()
			guard !location.urls.isEmpty else {
				return StorageUsage(location: location, byteCount: nil, exists: false)
			}

			let existingURLs = location.urls.filter {
				fileManager.fileExists(atPath: $0.path)
			}
			guard !existingURLs.isEmpty else {
				return StorageUsage(location: location, byteCount: nil, exists: false)
			}

			var byteCount: Int64 = 0
			for url in existingURLs {
				try Task.checkCancellation()
				byteCount += try directorySize(at: url, fileManager: fileManager)
			}
			return StorageUsage(location: location, byteCount: byteCount, exists: true)
		}
	}

	private static func directorySize(
		at url: URL,
		fileManager: FileManager
	) throws -> Int64 {
		guard !(try isSymbolicLink(url, fileManager: fileManager)) else { return 0 }
		guard
			let enumerator = fileManager.enumerator(
				at: url,
				includingPropertiesForKeys: [.fileSizeKey, .isSymbolicLinkKey]
			)
		else { return 0 }

		var total: Int64 = 0
		for case let fileURL as URL in enumerator {
			try Task.checkCancellation()
			// One call, both prefetched keys: an installation holds tens of thousands of files.
			let values = try fileURL.resourceValues(forKeys: [.fileSizeKey, .isSymbolicLinkKey])
			if values.isSymbolicLink == true {
				enumerator.skipDescendants()
				continue
			}
			total += Int64(values.fileSize ?? 0)
		}
		return total
	}

	private static func isSymbolicLink(_ url: URL, fileManager: FileManager) throws -> Bool {
		guard fileManager.fileExists(atPath: url.path) else { return false }
		return try url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true
	}
}
