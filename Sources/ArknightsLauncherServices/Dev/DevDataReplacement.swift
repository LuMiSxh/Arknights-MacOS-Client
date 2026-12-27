// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

/// Replaces several files and folders as one unit. Every source is copied to a staging sibling of
/// its destination first. Only then do the copies take the old places, and a failure restores them.
enum DevDataReplacement {
	struct Item {
		let source: URL
		let destination: URL
		let label: String
	}

	private struct Staged {
		let item: Item
		let copy: URL
	}

	/// Returns the destinations that were replaced. A missing source leaves its destination alone.
	static func perform(
		_ items: [Item],
		fileManager: FileManager,
		beforeSwap: () throws -> Void
	) throws -> Set<URL> {
		var staged: [Staged] = []
		defer {
			// A swapped copy has moved away, so this removes only unused staging.
			for entry in staged {
				// best effort: app-owned temporary copy.
				try? fileManager.removeItem(at: entry.copy)
			}
		}
		for item in items {
			try Task.checkCancellation()
			guard let sourceType = try itemType(at: item.source, fileManager: fileManager) else {
				continue
			}
			guard sourceType != .typeSymbolicLink,
				try itemType(at: item.destination, fileManager: fileManager) != .typeSymbolicLink
			else {
				throw DevDataImportError.symbolicLink(item: item.label)
			}
			do {
				let parent = item.destination.deletingLastPathComponent()
				try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
				try removeAbandonedStaging(of: item.destination, fileManager: fileManager)
				let copy = sibling(of: item.destination, role: "staging")
				staged.append(Staged(item: item, copy: copy))
				try fileManager.copyItem(at: item.source, to: copy)
			} catch {
				throw DevDataImportError.copyFailed(
					item: item.label, reason: error.localizedDescription)
			}
		}
		try Task.checkCancellation()
		try beforeSwap()
		try swap(staged, fileManager: fileManager)
		return Set(staged.map(\.item.destination))
	}

	static func itemType(at url: URL, fileManager: FileManager) throws -> FileAttributeType? {
		do {
			return try fileManager.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType
		} catch  where AppPaths.isMissingPathError(error) {
			return nil
		}
	}

	private static func swap(_ staged: [Staged], fileManager: FileManager) throws {
		var swapped: [(item: Item, backup: URL?)] = []
		do {
			for entry in staged {
				let destination = entry.item.destination
				var backup: URL?
				if try itemType(at: destination, fileManager: fileManager) != nil {
					let url = sibling(of: destination, role: "backup")
					try fileManager.moveItem(at: destination, to: url)
					backup = url
				}
				swapped.append((entry.item, backup))
				try fileManager.moveItem(at: entry.copy, to: destination)
			}
		} catch {
			try restore(swapped, fileManager: fileManager)
			throw DevDataImportError.copyFailed(
				item: "the data", reason: error.localizedDescription)
		}
		for backup in swapped.compactMap(\.backup) {
			try? fileManager.removeItem(at: backup)  // best effort: the replaced, app-owned copy.
		}
	}

	private static func restore(
		_ swapped: [(item: Item, backup: URL?)], fileManager: FileManager
	) throws {
		var failure: DevDataImportError?
		for (item, backup) in swapped.reversed() {
			do {
				if try itemType(at: item.destination, fileManager: fileManager) != nil {
					try fileManager.removeItem(at: item.destination)
				}
				if let backup {
					try fileManager.moveItem(at: backup, to: item.destination)
				}
			} catch {
				failure =
					failure
					?? DevDataImportError.restoreFailed(
						item: item.label, backupPath: backup?.path ?? item.destination.path)
			}
		}
		if let failure { throw failure }
	}

	private static func sibling(of url: URL, role: String) -> URL {
		url.deletingLastPathComponent().appending(
			path: ".\(url.lastPathComponent).import-\(role)-\(UUID().uuidString)")
	}

	/// A quit during an earlier import can leave a partial copy behind. Backups are never removed
	/// here, because one can hold the only copy of the old data.
	private static func removeAbandonedStaging(of url: URL, fileManager: FileManager) throws {
		let parent = url.deletingLastPathComponent()
		let prefix = ".\(url.lastPathComponent).import-staging-"
		for name in try fileManager.contentsOfDirectory(atPath: parent.path)
		where name.hasPrefix(prefix) {
			try fileManager.removeItem(at: parent.appending(path: name))
		}
	}
}
