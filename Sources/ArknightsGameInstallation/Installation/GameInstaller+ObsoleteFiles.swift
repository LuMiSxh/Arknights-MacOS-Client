// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation

extension GameInstaller {
	/// Removes files the previous state owned and the new manifest no longer lists, plus resource
	/// files that neither the manifest nor the game's indexes reference. Returns the cleanup
	/// version to record when the pass completed.
	func cleanupVersionAfterRemovingObsoleteFiles(
		previousFiles: [ManifestFile]?,
		manifest: GameManifest,
		in installDirectory: InstallerDirectory
	) -> Int? {
		let discovery = ObsoleteGameFiles.discover(
			manifestFiles: manifest.file,
			previousFiles: previousFiles,
			in: installDirectory,
			log: log
		)
		let removal = ObsoleteGameFiles.remove(discovery, in: installDirectory, log: log)
		guard removal.failures == 0, !removal.resourceIndexUnreadable else { return nil }
		return AppConstants.Game.obsoleteFileCleanupVersion
	}

	/// One cleanup pass for an install written before the cleanup existed. It compares disk
	/// contents with the recorded manifest and the game's own resource indexes, never with a
	/// network manifest, so startup can run it without a download.
	package func cleanObsoleteFiles(
		in installDirectory: URL
	) async throws -> ObsoleteFileRemoval? {
		var leaseAcquired = false
		do {
			return try withInstallLease(at: installDirectory) { lease in
				leaseAcquired = true
				return try cleanObsoleteFilesHoldingLease(in: lease.directory)
			}
		} catch {
			throw leaseAcquired ? error : mapInstallerFileSystemError(error)
		}
	}

	private func cleanObsoleteFilesHoldingLease(
		in installDirectory: InstallerDirectory
	) throws -> ObsoleteFileRemoval? {
		guard let state = try loadState(from: installDirectory) else { return nil }
		guard
			(state.obsoleteFileCleanupVersion ?? 0)
				< AppConstants.Game.obsoleteFileCleanupVersion
		else { return nil }
		guard let files = state.files else {
			// Without a recorded manifest there is nothing to compare against. Mark the pass done
			// so every launch does not retry it, and leave the files alone.
			try markObsoleteFilesCleaned(in: installDirectory)
			log?.info(.install, "obsolete-files-migration-skipped", ["reason": "no-manifest"])
			return nil
		}
		// An interrupted update has files that the recorded manifest does not list yet. Wait for a
		// launch without an unfinished download, so the sweep cannot delete them.
		guard
			try !InstallationStateReader.containsPartialDownload(
				in: installDirectory.url, fileManager: .default)
		else { return nil }
		let discovery = ObsoleteGameFiles.discover(
			manifestFiles: files,
			previousFiles: nil,
			in: installDirectory,
			log: log
		)
		// The state file is written when an install or update completes, so a newer unlisted file
		// comes from an unfinished one. The finished update runs its own cleanup.
		guard
			try !ObsoleteGameFiles.containsFile(
				placedAfter: installDirectory.file(
					named: AppConstants.Game.installedStateFileName),
				among: discovery,
				in: installDirectory)
		else {
			log?.info(.install, "obsolete-files-migration-skipped", ["reason": "unfinished-update"])
			return nil
		}
		let removal = ObsoleteGameFiles.remove(discovery, in: installDirectory, log: log)
		if removal.failures == 0, !removal.resourceIndexUnreadable {
			try markObsoleteFilesCleaned(in: installDirectory)
		}
		log?.info(
			.install, "obsolete-files-migration",
			["files": removal.files, "bytes": removal.bytes, "failures": removal.failures]
		)
		return removal
	}
}
