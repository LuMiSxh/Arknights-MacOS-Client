// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation

extension GameInstaller {
	package func install(
		configuration: GameConfiguration,
		region: GameRegion,
		into installDirectory: URL,
		verifyAllExistingFiles: Bool = false,
		progress: @escaping ProgressHandler
	) async throws -> InstallResult {
		// Only lease acquisition gets the lease mapping; body errors keep their per-step mapping.
		var leaseAcquired = false
		do {
			return try await withInstallLease(at: installDirectory) { lease in
				leaseAcquired = true
				return try await installHoldingLease(
					configuration: configuration,
					region: region,
					installationRoot: lease.directory,
					verifyAllExistingFiles: verifyAllExistingFiles,
					progress: progress
				)
			}
		} catch {
			throw leaseAcquired ? error : mapInstallerFileSystemError(error)
		}
	}

	private func installHoldingLease(
		configuration: GameConfiguration,
		region: GameRegion,
		installationRoot: InstallerDirectory,
		verifyAllExistingFiles: Bool,
		progress: @escaping ProgressHandler
	) async throws -> InstallResult {
		let (rawManifest, cdn) = try await Self.fetchRemoteResources {
			try await (
				api.manifest(for: configuration, region: region),
				api.cdnConfiguration(region: region)
			)
		}
		let manifest: GameManifest
		do {
			manifest = try validateManifest(rawManifest, in: installationRoot)
		} catch {
			throw mapInstallerFileSystemError(error)
		}
		do {
			try excludeFromBackup(installationRoot.url)
		} catch {
			log?.warning(
				.install, "backup-exclusion-failed",
				["path": installationRoot.url], error: error)
		}
		try compatibilityManager.restoreForUpdate(in: installationRoot.url)
		let previousState: InstalledState?
		do {
			previousState = try loadState(from: installationRoot)
		} catch {
			previousState = nil
			log?.warning(
				.install, "state-read-failed",
				["path": installationRoot.url], error: error)
		}
		let previousFiles = previousState?.files.map {
			Dictionary($0.map { ($0.path, $0) }, uniquingKeysWith: { existing, _ in existing })
		}
		let verification = try await pendingDownloads(
			in: manifest,
			installDirectory: installationRoot,
			previousFiles: previousFiles,
			verifyAllExistingFiles: verifyAllExistingFiles,
			progress: progress
		)
		let pendingFiles = try Self.downloadOrder(verification.files) { item in
			try partialByteCount(of: item, in: installationRoot)
		}
		let downloadedBytes = try Self.totalByteCount(of: pendingFiles)
		try requireFreeSpace(forPending: pendingFiles, in: installationRoot)
		log?.info(
			.install, "manifest-planned",
			[
				"files": manifest.file.count, "needed": pendingFiles.count,
				"bytes": downloadedBytes, "repair": verifyAllExistingFiles,
			]
		)
		let progressBaseline = try DownloadProgressBaseline(
			manifestFiles: manifest.file,
			pendingFiles: pendingFiles,
			isIncompleteInstallation: previousFiles == nil
		) { item in
			try partialByteCount(of: item, in: installationRoot)
		}
		let counter = ProgressCounter(
			totalBytes: progressBaseline.totalBytes,
			downloadedBytes: progressBaseline.downloadedBytes,
			completedFiles: progressBaseline.completedFiles,
			sequence: verification.lastSequence
		)
		if pendingFiles.isEmpty {
			try Task.checkCancellation()
			let cleanupVersion = cleanupVersionAfterRemovingObsoleteFiles(
				previousFiles: previousState?.files,
				manifest: manifest,
				in: installationRoot
			)
			try saveState(
				configuration: configuration,
				manifest: manifest,
				to: installationRoot,
				obsoleteFileCleanupVersion: cleanupVersion
			)
			return InstallResult(downloadedFiles: 0, downloadedBytes: 0)
		}
		await progress(await counter.current())
		let reuse = try await reuseSession(for: region, target: installationRoot)
		try Task.checkCancellation()
		try await InstallProgressMonitor.run(
			counter: counter,
			progress: progress
		) {
			try await withWindowedTaskGroup(
				pendingFiles,
				limit: concurrentDownloads,
				operation: { item in
					try await self.downloadOrReuse(
						item,
						manifest: manifest,
						cdn: cdn,
						installDirectory: installationRoot,
						counter: counter,
						progress: progress,
						region: region,
						reuse: reuse
					)
				}
			)
		}

		try Task.checkCancellation()
		let cleanupVersion = cleanupVersionAfterRemovingObsoleteFiles(
			previousFiles: previousState?.files,
			manifest: manifest,
			in: installationRoot
		)
		try saveState(
			configuration: configuration,
			manifest: manifest,
			to: installationRoot,
			obsoleteFileCleanupVersion: cleanupVersion
		)
		let reusedFiles = await reuse.tally.files
		let reusedBytes = await reuse.tally.bytes
		log?.debug(
			.install, "finished",
			[
				"files": pendingFiles.count, "bytes": downloadedBytes,
				"reusedFiles": reusedFiles, "reusedBytes": reusedBytes,
			]
		)
		return InstallResult(
			downloadedFiles: pendingFiles.count,
			downloadedBytes: downloadedBytes
		)
	}
}
