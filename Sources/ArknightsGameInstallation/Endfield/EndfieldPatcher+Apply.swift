// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import CHDiffPatch
import Darwin
import Foundation

extension EndfieldPatcher {
	private static let vfsPatchPrefix = "vfs_files/vfs_patch/"
	private static let diffSuffix = ".hdiff"

	/// Applies `hdiff_apply_file` from `CHDiffPatch` to produce `destination` from `oldFile` and
	/// `diffFile`. The diff may not declare a result larger than `maximumNewSize`. The C call
	/// cannot be interrupted, so cancellation takes effect between files.
	@concurrent
	static func applyBinaryDiff(
		oldFile: URL,
		diffFile: URL,
		destination: URL,
		maximumNewSize: Int64
	) async throws {
		let partial = destination.deletingLastPathComponent()
			.appending(path: destination.lastPathComponent + ".patch.part")
		// best effort: remove a stale app-owned patch output before the C writer opens it
		try? FileManager.default.removeItem(at: partial)
		let status = oldFile.path.withCString { oldPtr in
			diffFile.path.withCString { diffPtr in
				partial.path.withCString { outPtr in
					hdiff_apply_file(oldPtr, diffPtr, outPtr, UInt64(max(0, maximumNewSize)))
				}
			}
		}
		guard status == HDIFF_OK else {
			// best effort: remove failed patch output
			try? FileManager.default.removeItem(at: partial)
			throw EndfieldInstallError.patchFailed("hpatchz failed with code \(status.rawValue)")
		}
		guard rename(partial.path, destination.path) == 0 else {
			// best effort: remove temp file if rename fails
			try? FileManager.default.removeItem(at: partial)
			throw POSIXError(.init(rawValue: errno) ?? .EIO)
		}
	}

	/// Applies deletions, replacement files, and diffs from an extracted patch under
	/// `gameDirectory`, then checks every verify entry.
	@concurrent
	static func applyExtractedPatchDirectory(
		patchRoot: URL,
		gameDirectory: InstallerDirectory,
		verifyEntries: [VerifyEntry] = []
	) async throws {
		try applyDeleteList(patchRoot: patchRoot, gameDirectory: gameDirectory)

		let expectedSizes = Dictionary(
			verifyEntries.compactMap { entry in entry.size.map { (entry.path, $0) } },
			uniquingKeysWith: { _, latest in latest })
		for (itemURL, relativePath) in try payloadFiles(under: patchRoot) {
			try Task.checkCancellation()
			let target =
				relativePath.hasPrefix(vfsPatchPrefix)
				? String(relativePath.dropFirst(vfsPatchPrefix.count)) : relativePath
			if target.hasSuffix(diffSuffix) {
				let targetPath = String(target.dropLast(diffSuffix.count))
				let destination = try gameDirectory.archiveDestination(
					parts: try Zip64StreamReader.validatedComponents(for: targetPath),
					isDirectory: false)
				guard FileManager.default.fileExists(atPath: destination.url.path) else {
					throw EndfieldInstallError.patchFailed(
						"missing base file for diff: \(targetPath)")
				}
				try await applyBinaryDiff(
					oldFile: destination.url, diffFile: itemURL, destination: destination.url,
					maximumNewSize: expectedSizes[targetPath]
						?? AppConstants.Endfield.patchPayloadMaximumBytes)
			} else {
				try copyReplacement(
					itemURL, to: target, gameDirectory: gameDirectory)
			}
		}

		for entry in verifyEntries {
			try Task.checkCancellation()
			let destination = try gameDirectory.archiveDestination(
				parts: try Zip64StreamReader.validatedComponents(for: entry.path),
				isDirectory: false)
			guard FileManager.default.fileExists(atPath: destination.url.path) else {
				throw EndfieldInstallError.patchFailed("missing verified file: \(entry.path)")
			}
			let actualMD5 = try await ManifestChecksum.md5(
				ofFileAt: destination.url, expected: entry.md5)
			guard ManifestChecksum.matches(actualMD5, expected: entry.md5) else {
				throw InstallerError.checksumMismatch(
					path: entry.path, expected: entry.md5, actual: actualMD5)
			}
			if let size = entry.size, let actual = try destination.stat()?.st_size,
				Int64(actual) != size
			{
				throw InstallerError.downloadedSizeMismatch(
					path: entry.path, expected: size, actual: Int64(actual))
			}
		}
	}

	private static func applyDeleteList(patchRoot: URL, gameDirectory: InstallerDirectory) throws {
		let listURL = patchRoot.appending(path: "delete_files.txt")
		guard FileManager.default.fileExists(atPath: listURL.path) else { return }
		let data = try BoundedFileReader.readRegularFile(
			at: listURL, maximumBytes: AppConstants.Endfield.patchManifestMaximumBytes)
		guard let text = String(data: data, encoding: .utf8) else {
			throw EndfieldInstallError.patchFailed("delete_files.txt is not UTF-8")
		}
		for line in text.split(whereSeparator: \.isNewline) {
			let relative = line.trimmingCharacters(in: .whitespacesAndNewlines)
			guard !relative.isEmpty else { continue }
			let parts = try Zip64StreamReader.validatedComponents(for: relative)
			do {
				let file = try gameDirectory.file(at: parts.joined(separator: "/"))
				if try file.stat() != nil { try file.unlink() }
			} catch let error as POSIXError where error.code == .ENOENT {
				continue
			} catch let error as InstallerFileSystemError {
				throw error.installerError
			}
		}
	}

	private static func copyReplacement(
		_ source: URL,
		to relativePath: String,
		gameDirectory: InstallerDirectory
	) throws {
		let destination = try gameDirectory.archiveDestination(
			parts: try Zip64StreamReader.validatedComponents(for: relativePath),
			isDirectory: false)
		let partial = destination.sibling(named: destination.name + ".patch.part")
		if try partial.stat() != nil { try partial.unlink() }
		try FileManager.default.copyItem(at: source, to: partial.url)
		do {
			try partial.rename(to: destination)
		} catch {
			// best effort: remove temp copy on rename failure
			try? FileManager.default.removeItem(at: partial.url)
			throw error
		}
	}

	/// Regular files below `patchRoot` with their relative paths, excluding the patch's own
	/// bookkeeping files. A symbolic link anywhere is an error.
	private static func payloadFiles(under patchRoot: URL) throws -> [(URL, String)] {
		guard
			let enumerator = FileManager.default.enumerator(
				at: patchRoot,
				includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
				options: [.skipsHiddenFiles]
			)
		else { return [] }
		let baseComponents = patchRoot.standardizedFileURL.pathComponents
		var files: [(URL, String)] = []
		for case let itemURL as URL in enumerator {
			let values = try itemURL.resourceValues(forKeys: [
				.isRegularFileKey, .isSymbolicLinkKey,
			])
			if values.isSymbolicLink == true {
				throw InstallerError.symbolicLinkInInstallPath(itemURL)
			}
			guard values.isRegularFile == true else { continue }
			let relative = itemURL.standardizedFileURL.pathComponents
				.dropFirst(baseComponents.count).joined(separator: "/")
			if relative == "delete_files.txt" || relative == "hdifffiles.txt" { continue }
			files.append((itemURL, relative))
		}
		return files
	}
}
