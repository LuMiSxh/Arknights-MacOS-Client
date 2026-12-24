// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation

enum DiskCapacityError: LauncherDiagnosticError, Sendable {
	case noExistingAncestor(URL)
	case resourceValuesUnavailable(URL)
	case resourceValuesReadFailed(URL, String)

	package var errorDescription: String? {
		String(localized: "Disk capacity could not be determined for the selected location.")
	}

	package var diagnosticDescription: String {
		switch self {
		case .noExistingAncestor(let url):
			"No existing directory was found for disk-capacity inspection: \(url.path)"
		case .resourceValuesUnavailable(let url):
			"Disk-capacity resource values were unavailable at \(url.path)"
		case .resourceValuesReadFailed(let url, let reason):
			"Disk-capacity resource values could not be read at \(url.path): \(reason)"
		}
	}
}

extension GameInstaller {
	// Only files that need a download count, minus bytes already held in `.part` files. Present,
	// valid files take no new space, so a repair of a complete install needs almost none.
	func requireFreeSpace(
		forPending pendingFiles: [ManifestFile],
		in installationRoot: InstallerDirectory
	) throws {
		var required: Int64 = 0
		for item in pendingFiles {
			let partial = min(try partialByteCount(of: item, in: installationRoot), item.byteCount)
			required += item.byteCount - partial
		}
		guard required > 0 else { return }
		let available = try availableCapacity(installationRoot.url)
		if available < required {
			throw InstallerError.insufficientDiskSpace(required: required, available: available)
		}
	}

	// Walks up to the nearest existing ancestor because `url` (e.g. a not-yet-created install
	// directory) may not exist yet.
	package static func availableCapacityBytes(
		at url: URL, fileManager: FileManager = .default
	) throws
		-> Int64
	{
		var directory = url
		while !fileManager.fileExists(atPath: directory.path) {
			let parent = directory.deletingLastPathComponent()
			guard parent != directory else { throw DiskCapacityError.noExistingAncestor(url) }
			directory = parent
		}
		do {
			let values = try directory.resourceValues(
				forKeys: [.isDirectoryKey, .volumeAvailableCapacityForImportantUsageKey])
			guard values.isDirectory == true else {
				throw DiskCapacityError.resourceValuesUnavailable(directory)
			}
			guard let capacity = values.volumeAvailableCapacityForImportantUsage else {
				throw DiskCapacityError.resourceValuesUnavailable(directory)
			}
			return capacity
		} catch let error as DiskCapacityError {
			throw error
		} catch {
			throw DiskCapacityError.resourceValuesReadFailed(
				directory,
				error.localizedDescription
			)
		}
	}
}
