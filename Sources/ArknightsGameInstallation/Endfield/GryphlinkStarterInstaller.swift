// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation

/// Installs the official GRYPHLINK starter (`Games.exe` and its sibling DLLs) inside the Endfield
/// Wine prefix so `stepministrator.exe` can spawn `Endfield.exe` with `Games.exe` as its parent.
package actor GryphlinkStarterInstaller {
	private let api: EndfieldLauncherAPI
	private let chunkSession: HTTPChunkSession
	private let server: EndfieldServer
	private let log: LauncherLog?

	package init(
		api: EndfieldLauncherAPI = EndfieldLauncherAPI(),
		session: URLSession = .shared,
		server: EndfieldServer = .global,
		log: LauncherLog? = nil
	) {
		self.api = api
		chunkSession = HTTPChunkSession(
			configuration: session.configuration,
			redirectValidator: DownloadHTTPPolicy.redirectValidator(for: server),
			maximumBufferedBytes: AppConstants.Network.maximumBufferedStreamBytes
		)
		self.server = server
		self.log = log
	}

	/// Returns the Windows path (e.g. `C:\Program Files\GRYPHLINK\1.6.0\Games.exe`) of an already
	/// installed starter in `prefix`, or installs the latest release when missing.
	package func ensureInstalled(
		in prefix: URL,
		downloadsDirectory: URL,
		server: EndfieldServer? = nil
	) async throws -> String {
		if let existing = Self.installedWindowsStarterPath(in: prefix) {
			return existing
		}
		let targetServer = server ?? self.server
		let release = try await api.fetchLauncherRelease(for: targetServer)
		return try await install(
			release: release, in: prefix, downloadsDirectory: downloadsDirectory,
			server: targetServer)
	}

	package static func installedWindowsStarterPath(in prefix: URL) -> String? {
		let root = AppPaths.endfieldGryphlinkDirectory(in: prefix)
		let entries: [URL]
		do {
			entries = try FileManager.default.contentsOfDirectory(
				at: root, includingPropertiesForKeys: [.isDirectoryKey],
				options: [.skipsHiddenFiles]
			)
		} catch {
			return nil
		}
		let versions =
			entries
			.filter { $0.lastPathComponent.wholeMatch(of: /\d+(\.\d+)+/) != nil }
			.sorted {
				$0.lastPathComponent.localizedStandardCompare($1.lastPathComponent)
					== .orderedDescending
			}
		for directory in versions {
			let starter = directory.appending(path: AppConstants.Endfield.starterExecutableName)
			if FileManager.default.fileExists(atPath: starter.path) {
				return
					"C:\\Program Files\\GRYPHLINK\\\(directory.lastPathComponent)\\\(AppConstants.Endfield.starterExecutableName)"
			}
		}
		return nil
	}

	package func install(
		release: GryphlinkLauncherRelease,
		in prefix: URL,
		downloadsDirectory: URL,
		server: EndfieldServer? = nil
	) async throws -> String {
		let targetServer = server ?? self.server
		let targetDir = AppPaths.endfieldGryphlinkDirectory(in: prefix)
			.appending(path: release.version, directoryHint: .isDirectory)
		let starterFile = targetDir.appending(path: AppConstants.Endfield.starterExecutableName)
		if FileManager.default.fileExists(atPath: starterFile.path) {
			return
				"C:\\Program Files\\GRYPHLINK\\\(release.version)\\\(AppConstants.Endfield.starterExecutableName)"
		}

		try FileManager.default.createDirectory(
			at: downloadsDirectory, withIntermediateDirectories: true)
		let tempDir = downloadsDirectory.appending(
			path: "gryphlink-\(UUID().uuidString)", directoryHint: .isDirectory)
		try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
		defer {
			// best effort: remove temporary GRYPHLINK download directory
			try? FileManager.default.removeItem(at: tempDir)
		}

		let archiveURL = tempDir.appending(path: "gryphlink-\(release.version).zip")
		let written = try await chunkSession.downloadWholeFile(
			release.url, to: archiveURL, server: targetServer, maximumBytes: release.size,
			log: log)
		guard written == release.size else {
			throw InstallerError.downloadedSizeMismatch(
				path: release.url.lastPathComponent, expected: release.size, actual: written)
		}
		let actualMD5 = try await ManifestChecksum.md5(ofFileAt: archiveURL, expected: release.md5)
		guard ManifestChecksum.matches(actualMD5, expected: release.md5) else {
			throw InstallerError.checksumMismatch(
				path: release.url.lastPathComponent, expected: release.md5, actual: actualMD5)
		}

		try await Self.extractValidatedLauncherArchive(archiveURL, to: targetDir, log: log)
		return
			"C:\\Program Files\\GRYPHLINK\\\(release.version)\\\(AppConstants.Endfield.starterExecutableName)"
	}

	/// Extracts a launcher archive that contains the starter into `targetDirectory`, staging
	/// it beside the target and moving it into place only when every entry succeeded.
	@concurrent
	static func extractValidatedLauncherArchive(
		_ archiveURL: URL,
		to targetDirectory: URL,
		log: LauncherLog? = nil
	) async throws {
		let archive = try await Zip64StreamReader.openLocalArchive(at: archiveURL)
		guard
			archive.directory.entries.contains(where: {
				$0.name == AppConstants.Endfield.starterExecutableName
			})
		else {
			throw EndfieldInstallError.invalidLauncherRelease(
				"launcher archive has no \(AppConstants.Endfield.starterExecutableName)")
		}

		let parent = targetDirectory.deletingLastPathComponent()
		try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
		let staged = parent.appending(
			path: ".\(targetDirectory.lastPathComponent).new", directoryHint: .isDirectory)
		if FileManager.default.fileExists(atPath: staged.path) {
			try FileManager.default.removeItem(at: staged)
		}
		do {
			try await withInstallLease(at: staged) { lease in
				try await Zip64StreamReader.extractAll(archive, into: lease.directory, log: log)
			}
			if FileManager.default.fileExists(atPath: targetDirectory.path) {
				try FileManager.default.removeItem(at: targetDirectory)
			}
			try FileManager.default.moveItem(at: staged, to: targetDirectory)
		} catch {
			// best effort: remove failed staging directory
			try? FileManager.default.removeItem(at: staged)
			throw error
		}
	}
}
