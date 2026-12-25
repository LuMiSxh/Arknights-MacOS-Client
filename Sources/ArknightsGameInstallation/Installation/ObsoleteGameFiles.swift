// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Darwin
import Foundation

/// Files the installer removed because no current manifest or game index references them.
package struct ObsoleteFileRemoval: Sendable, Equatable {
	package let files: Int
	package let bytes: Int64
	/// Files that could not be removed and remain on disk.
	package let failures: Int
	/// An existing resource index could not be read, so the resource tree was not swept.
	package let resourceIndexUnreadable: Bool
}

/// The game's own resource layout, as shipped by every supported server.
enum GameInstallLayout {
	static let resourceDirectory = "Arknights_Data/StreamingAssets/AB/Windows"
	static let persistentBundleDirectory = "Arknights_Data/PersistentData/Bundles"
	static let hotUpdateIndex = "hot_update_list.json"
	static let persistentResourceIndex = "persistent_res_list.json"

	/// Game-written paths that never belong to the installer manifest. A manifest cannot put a
	/// file here, and the cleanup never enters them.
	static let protectedComponents: Set<String> = [
		"persistentdata", "crashsightlog", "mmkv", "hgdownload", "hgeventlog_encrypted",
		AppConstants.Game.installerStagingDirectoryName.lowercased(),
		AppConstants.Game.installedStateFileName.lowercased(),
	]
}

enum ObsoleteGameFiles {
	struct Discovery {
		/// The paths a cleanup pass would remove.
		let paths: [String]
		/// The resource tree has an index that cannot be read, so it was not swept.
		let resourceIndexUnreadable: Bool
	}

	static func discover(
		manifestFiles: [ManifestFile],
		previousFiles: [ManifestFile]?,
		in installDirectory: InstallerDirectory,
		log: LauncherLog?
	) -> Discovery {
		let manifestKeys = Set(manifestFiles.compactMap { pathKey($0.path) })
		var candidates = previousCandidates(
			previousFiles, keeping: manifestKeys, in: installDirectory)
		guard let liveKeys = liveResourceKeys(in: installDirectory, log: log) else {
			return Discovery(paths: candidates.values.sorted(), resourceIndexUnreadable: true)
		}
		addResourceCandidates(
			in: installDirectory,
			keeping: manifestKeys.union(liveKeys),
			to: &candidates
		)
		return Discovery(paths: candidates.values.sorted(), resourceIndexUnreadable: false)
	}

	/// True when a discovered file was put in place after `reference`. The status change time
	/// counts because a cross-region clone keeps the donor's modification date.
	static func containsFile(
		placedAfter reference: InstallerFile,
		among discovery: Discovery,
		in installDirectory: InstallerDirectory
	) throws -> Bool {
		guard let recorded = try reference.stat()?.st_ctimespec else { return false }
		return try discovery.paths.contains { path in
			guard let placed = try installDirectory.file(at: path).stat()?.st_ctimespec else {
				return false
			}
			return (placed.tv_sec, placed.tv_nsec) > (recorded.tv_sec, recorded.tv_nsec)
		}
	}

	/// Deletes the discovered files. Individual failures are logged and counted so an update can
	/// finish even when the disk refuses one deletion.
	static func remove(
		_ discovery: Discovery,
		in installDirectory: InstallerDirectory,
		log: LauncherLog?
	) -> ObsoleteFileRemoval {
		var removedFiles = 0
		var removedBytes: Int64 = 0
		var failures = 0
		for path in discovery.paths {
			do {
				let entry = try installDirectory.file(at: path)
				guard let attributes = regularAttributes(of: entry) else { continue }
				try entry.unlink()
				removedFiles += 1
				removedBytes += Int64(attributes.st_size)
				removeIfPresent(entry.sibling(named: entry.name + ".part"), log: log)
			} catch {
				failures += 1
				log?.debug(
					.install, "obsolete-file-remove-failed",
					["path": path, "error": String(describing: error)])
			}
		}
		if removedFiles > 0 || failures > 0 {
			log?.info(
				.install, "obsolete-files-removed",
				["files": removedFiles, "bytes": removedBytes, "failures": failures])
		}
		return ObsoleteFileRemoval(
			files: removedFiles,
			bytes: removedBytes,
			failures: failures,
			resourceIndexUnreadable: discovery.resourceIndexUnreadable
		)
	}

	private static func previousCandidates(
		_ previousFiles: [ManifestFile]?,
		keeping manifestKeys: Set<String>,
		in installDirectory: InstallerDirectory
	) -> [String: String] {
		var candidates: [String: String] = [:]
		for file in previousFiles ?? [] {
			guard let relative = safePath(file.path),
				let key = pathKey(relative),
				!manifestKeys.contains(key),
				!isProtected(relative)
			else { continue }
			guard let entry = entry(at: relative, in: installDirectory),
				regularAttributes(of: entry) != nil
			else { continue }
			candidates[key] = relative
		}
		return candidates
	}

	/// The resource tree holds only launcher-installed bundles, but the game may add hot-update
	/// names to its index after a launch. Anything a current index still names stays.
	private static func addResourceCandidates(
		in installDirectory: InstallerDirectory,
		keeping liveKeys: Set<String>,
		to candidates: inout [String: String]
	) {
		let resourceRoot = GameInstallLayout.resourceDirectory
		guard let directory = entry(at: resourceRoot, in: installDirectory),
			isDirectory(directory),
			let enumerator = FileManager.default.enumerator(
				at: directory.url,
				includingPropertiesForKeys: [
					.isRegularFileKey, .isSymbolicLinkKey, .isDirectoryKey,
				],
				options: [.skipsHiddenFiles, .skipsPackageDescendants]
			)
		else { return }

		for case let url as URL in enumerator {
			guard let values = tryPropertyValues(of: url) else { continue }
			if values.isSymbolicLink == true {
				if values.isDirectory == true { enumerator.skipDescendants() }
				continue
			}
			guard values.isRegularFile == true,
				!isProtectedIndex(url.lastPathComponent),
				let relative = relativePath(of: url, under: installDirectory.url),
				let key = pathKey(relative),
				!liveKeys.contains(key)
			else { continue }
			guard let file = entry(at: relative, in: installDirectory),
				regularAttributes(of: file) != nil
			else { continue }
			candidates[key] = relative
		}
	}

	/// `nil` when an existing index cannot be read. The sweep then stops instead of guessing.
	private static func liveResourceKeys(
		in installDirectory: InstallerDirectory,
		log: LauncherLog?
	) -> Set<String>? {
		var keys = Set<String>()
		let streamingIndex =
			GameInstallLayout.resourceDirectory + "/" + GameInstallLayout.hotUpdateIndex
		if let indexKey = pathKey(streamingIndex) {
			keys.insert(indexKey)
		}
		for index in [
			streamingIndex,
			GameInstallLayout.persistentBundleDirectory + "/" + GameInstallLayout.hotUpdateIndex,
		] {
			switch readIndex(at: index, in: installDirectory, log: log) {
			case .missing:
				continue
			case .unreadable:
				return nil
			case .found(let document):
				insertResourceNames(from: document, into: &keys)
			}
		}
		// A persistent resource list names bundles meant to live in PersistentData. When that
		// copy exists, the streaming copy is the old one left behind. Without it the streaming
		// file is still the fallback, so keep it.
		switch readIndex(
			at: GameInstallLayout.persistentBundleDirectory + "/"
				+ GameInstallLayout.persistentResourceIndex,
			in: installDirectory,
			log: log
		) {
		case .missing:
			break
		case .unreadable:
			return nil
		case .found(let document):
			for item in document.abInfos {
				guard let relative = safePath(item.name) else { continue }
				if persistentOverrideExists(relative, in: installDirectory) { continue }
				if let key = pathKey(GameInstallLayout.resourceDirectory + "/" + relative) {
					keys.insert(key)
				}
			}
		}
		return keys
	}

	private static func insertResourceNames(
		from document: ResourceIndex,
		into keys: inout Set<String>
	) {
		if let manifestName = document.manifestName,
			let key = pathKey(GameInstallLayout.resourceDirectory + "/" + manifestName)
		{
			keys.insert(key)
		}
		for item in document.abInfos {
			guard let relative = safePath(item.name),
				let key = pathKey(GameInstallLayout.resourceDirectory + "/" + relative)
			else { continue }
			keys.insert(key)
		}
	}

	private static func persistentOverrideExists(
		_ relativePath: String,
		in installDirectory: InstallerDirectory
	) -> Bool {
		guard
			let file = entry(
				at: GameInstallLayout.persistentBundleDirectory + "/" + relativePath,
				in: installDirectory
			),
			let attributes = regularAttributes(of: file)
		else { return false }
		return attributes.st_size > 0
	}

	private static func readIndex(
		at path: String,
		in installDirectory: InstallerDirectory,
		log: LauncherLog?
	) -> IndexReadResult {
		guard let file = entry(at: path, in: installDirectory) else { return .missing }
		let attributes: stat
		do {
			guard let found = try file.stat() else { return .missing }
			attributes = found
		} catch {
			log?.warning(.install, "obsolete-index-unreadable", ["path": path], error: error)
			return .unreadable
		}
		guard attributes.st_mode & S_IFMT == S_IFREG,
			attributes.st_size >= 0,
			Int64(attributes.st_size) <= AppConstants.Game.gameResourceIndexMaximumBytes
		else {
			log?.warning(.install, "obsolete-index-unreadable", ["path": path])
			return .unreadable
		}
		do {
			let data = try Data(contentsOf: file.url, options: [.mappedIfSafe])
			return .found(try JSONDecoder().decode(ResourceIndex.self, from: data))
		} catch {
			log?.warning(.install, "obsolete-index-unreadable", ["path": path], error: error)
			return .unreadable
		}
	}

	private static func entry(
		at relativePath: String,
		in installDirectory: InstallerDirectory
	) -> InstallerFile? {
		do {
			return try installDirectory.file(at: relativePath)
		} catch {
			return nil
		}
	}

	private static func regularAttributes(of entry: InstallerFile) -> stat? {
		do {
			guard let attributes = try entry.stat(),
				attributes.st_mode & S_IFMT == S_IFREG
			else { return nil }
			return attributes
		} catch {
			return nil
		}
	}

	private static func isDirectory(_ entry: InstallerFile) -> Bool {
		do {
			guard let attributes = try entry.stat() else { return false }
			return attributes.st_mode & S_IFMT == S_IFDIR
		} catch {
			return false
		}
	}

	private static func tryPropertyValues(
		of url: URL
	) -> URLResourceValues? {
		do {
			return try url.resourceValues(
				forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .isDirectoryKey])
		} catch {
			return nil
		}
	}

	private static func safePath(_ rawPath: String) -> String? {
		do {
			return try GameInstaller.safeRelativePath(rawPath)
		} catch {
			return nil
		}
	}

	private static func pathKey(_ rawPath: String) -> String? {
		guard let relative = safePath(rawPath) else { return nil }
		return GameInstaller.manifestPathKey(relative)
	}

	private static func isProtected(_ relativePath: String) -> Bool {
		relativePath.split(separator: "/").contains { component in
			GameInstallLayout.protectedComponents.contains(
				String(component).precomposedStringWithCanonicalMapping.lowercased())
		}
	}

	private static func isProtectedIndex(_ name: String) -> Bool {
		name == GameInstallLayout.hotUpdateIndex
			|| name == GameInstallLayout.persistentResourceIndex
	}

	private static func relativePath(of url: URL, under root: URL) -> String? {
		// The enumerator may return `/private/var` paths for a root opened as `/var`.
		let rootPath = root.resolvingSymlinksInPath().standardizedFileURL.path
		let path = url.resolvingSymlinksInPath().standardizedFileURL.path
		let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
		guard path.hasPrefix(prefix) else { return nil }
		return String(path.dropFirst(prefix.count))
	}

	private static func removeIfPresent(_ entry: InstallerFile, log: LauncherLog?) {
		do {
			guard let attributes = try entry.stat(),
				attributes.st_mode & S_IFMT == S_IFREG
			else { return }
			try entry.unlink()
		} catch {
			log?.debug(
				.install, "obsolete-partial-remove-failed",
				["error": String(describing: error)])
		}
	}

	private enum IndexReadResult {
		case missing
		case unreadable
		case found(ResourceIndex)
	}

	private struct ResourceIndex: Decodable {
		struct Entry: Decodable {
			let name: String
		}

		let manifestName: String?
		let abInfos: [Entry]
	}
}
