// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation

/// The manifest files that a verification pass found damaged or missing, in manifest order, and
/// the files that no current manifest or game index references.
package struct GameFileVerification: Sendable, Equatable {
	package let damagedPaths: [String]
	package let obsoletePaths: [String]
	package let obsoleteByteCount: Int64

	package init(
		damagedPaths: [String],
		obsoletePaths: [String] = [],
		obsoleteByteCount: Int64 = 0
	) {
		self.damagedPaths = damagedPaths
		self.obsoletePaths = obsoletePaths
		self.obsoleteByteCount = obsoleteByteCount
	}
}

extension GameInstaller {
	/// Hashes the installed files against the manifest. Downloads, renames, and deletes nothing.
	package func verify(
		configuration: GameConfiguration,
		region: GameRegion,
		in installDirectory: URL,
		progress: @escaping ProgressHandler
	) async throws -> GameFileVerification {
		// Only lease acquisition gets the lease mapping; body errors keep their own type.
		var leaseAcquired = false
		do {
			return try await withInstallLease(at: installDirectory) { lease in
				leaseAcquired = true
				let manifest = try await Self.fetchRemoteResources {
					try await api.manifest(for: configuration, region: region)
				}
				try validateManifestPaths(manifest)
				let verification = try await pendingDownloads(
					in: manifest,
					installDirectory: lease.directory,
					previousFiles: nil,
					verifyAllExistingFiles: true,
					progress: progress
				)
				let obsolete = ObsoleteGameFiles.discover(
					manifestFiles: manifest.file,
					previousFiles: nil,
					in: lease.directory,
					log: log
				)
				let obsoleteBytes = obsolete.files.reduce(Int64(0)) {
					$0 + $1.byteCount
				}
				if !obsolete.files.isEmpty || obsolete.resourceIndexUnreadable {
					log?.info(
						.install, "obsolete-files-found",
						[
							"files": obsolete.files.count, "bytes": obsoleteBytes,
							"indexUnreadable": obsolete.resourceIndexUnreadable,
						])
				}
				return GameFileVerification(
					damagedPaths: verification.files.map(\.path),
					obsoletePaths: obsolete.files.map(\.path),
					obsoleteByteCount: obsoleteBytes
				)
			}
		} catch {
			throw leaseAcquired ? error : mapInstallerFileSystemError(error)
		}
	}
}
