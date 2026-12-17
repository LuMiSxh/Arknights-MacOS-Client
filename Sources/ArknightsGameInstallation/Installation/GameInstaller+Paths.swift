// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Darwin
import Foundation

extension GameInstaller {
	@discardableResult
	func validateManifest(
		_ manifest: GameManifest, in installDirectory: InstallerDirectory
	)
		throws -> GameManifest
	{
		let validated = try validateManifestPaths(manifest)
		for item in validated.file {
			let path = try Self.safeRelativePath(item.path)
			let destination = try installDirectory.file(at: path, createParents: true)
			try assertRegularDestinationIfPresent(destination)
			let partial = destination.sibling(named: destination.name + ".part")
			try assertSafeExistingPartialFile(at: partial)
		}
		return validated
	}

	@discardableResult
	func validateManifestPaths(_ manifest: GameManifest) throws -> GameManifest {
		_ = try Self.safeRelativePath(manifest.source)
		_ = try Self.totalByteCount(of: manifest.file)
		var uniqueFiles: [ManifestFile] = []
		uniqueFiles.reserveCapacity(manifest.file.count)
		var uniquePaths: [String] = []
		uniquePaths.reserveCapacity(manifest.file.count)
		var entryByKey: [String: (relativePath: String, item: ManifestFile)] = [:]

		for item in manifest.file {
			let path = try Self.safeRelativePath(item.path)
			let canonicalPath = item.path.hasPrefix("/") ? "/" + path : path
			let normalized =
				canonicalPath == item.path
				? item
				: ManifestFile(path: canonicalPath, hash: item.hash, size: item.size)
			let key = Self.manifestPathKey(path)
			if let existing = entryByKey[key] {
				// Publisher manifests can repeat identical entries under repeated leading slashes.
				guard existing.relativePath == path,
					existing.item.hash == normalized.hash,
					existing.item.byteCount == normalized.byteCount
				else {
					throw InstallerError.duplicateManifestPath(item.path)
				}
				continue
			}
			entryByKey[key] = (relativePath: path, item: normalized)
			uniqueFiles.append(normalized)
			uniquePaths.append(path)
		}

		var ownerByInstallerPathKey = [
			Self.manifestPathKey(AppConstants.Game.installedStateFileName):
				AppConstants.Game.installedStateFileName,
			Self.manifestPathKey(AppConstants.Game.installerStagingDirectoryName):
				AppConstants.Game.installerStagingDirectoryName,
		]
		for (index, path) in uniquePaths.enumerated() {
			let originalPath = uniqueFiles[index].path
			if path.split(separator: "/").contains(where: {
				Self.manifestPathKey(String($0))
					== Self.manifestPathKey(AppConstants.Game.installerStagingDirectoryName)
			}) {
				throw InstallerError.conflictingManifestPaths(
					AppConstants.Game.installerStagingDirectoryName,
					originalPath
				)
			}
			for installerPath in [path, path + ".part"] {
				let key = Self.manifestPathKey(installerPath)
				if let existingOwner = ownerByInstallerPathKey[key] {
					throw InstallerError.conflictingManifestPaths(existingOwner, originalPath)
				}
				ownerByInstallerPathKey[key] = originalPath
			}
		}

		for child in ownerByInstallerPathKey.keys.sorted() {
			var parent = child
			while let separator = parent.lastIndex(of: "/") {
				parent = String(parent[..<separator])
				if let parentOwner = ownerByInstallerPathKey[parent] {
					throw InstallerError.conflictingManifestPaths(
						parentOwner,
						ownerByInstallerPathKey[child] ?? child
					)
				}
			}
		}
		return GameManifest(source: manifest.source, file: uniqueFiles)
	}

	static func totalByteCount(of files: [ManifestFile]) throws -> Int64 {
		var total: Int64 = 0
		for item in files {
			guard item.byteCount <= GameManifest.maximumFileByteCount else {
				throw LauncherError.invalidResponse
			}
			let (sum, overflow) = total.addingReportingOverflow(item.byteCount)
			guard !overflow else { throw LauncherError.invalidResponse }
			total = sum
			guard total <= GameManifest.maximumTotalByteCount else {
				throw LauncherError.invalidResponse
			}
		}
		return total
	}

	static func safeRelativePath(_ input: String) throws -> String {
		// Publisher manifests normally prefix paths with one slash, and occasionally repeat it.
		let relativeInput = input.drop(while: { $0 == "/" })
		let components = relativeInput.split(separator: "/", omittingEmptySubsequences: false)
		guard !components.isEmpty,
			components.allSatisfy({ component in
				!component.isEmpty
					&& component != "."
					&& component != ".."
					&& !component.contains("\\")
					&& !component.contains(where: { $0.isNewline || $0.asciiValue == 0 })
			})
		else {
			throw InstallerError.invalidManifestPath(input)
		}
		return components.joined(separator: "/")
	}

	func assertSafeExistingPartialFile(at partial: InstallerFile) throws {
		guard let attributes = try partial.stat() else { return }
		guard attributes.st_mode & S_IFMT == S_IFREG, attributes.st_nlink == 1 else {
			throw InstallerError.unsafeInstallerTemporaryFile(partial.url)
		}
	}

	func assertRegularDestinationIfPresent(_ destination: InstallerFile) throws {
		guard let attributes = try destination.stat() else { return }
		guard attributes.st_mode & S_IFMT == S_IFREG else {
			throw InstallerError.unsafeInstallerTemporaryFile(destination.url)
		}
	}

	func installFile(
		at relativePath: String,
		inside installDirectory: InstallerDirectory,
		createParents: Bool = false
	) throws -> InstallerFile {
		do {
			return try installDirectory.file(at: relativePath, createParents: createParents)
		} catch {
			throw mapInstallerFileSystemError(error)
		}
	}

	func stagingDirectory(in installDirectory: InstallerDirectory) throws -> InstallerDirectory {
		do {
			return try installDirectory.stagingDirectory(
				named: AppConstants.Game.installerStagingDirectoryName
			)
		} catch {
			throw mapInstallerFileSystemError(error)
		}
	}

	func fileSize(at file: InstallerFile) throws -> Int64? {
		guard let attributes = try file.stat() else { return nil }
		guard attributes.st_mode & S_IFMT == S_IFREG, attributes.st_size >= 0 else {
			throw InstallerError.unsafeInstallerTemporaryFile(file.url)
		}
		return Int64(attributes.st_size)
	}

	func mapInstallerFileSystemError(_ error: any Error) -> any Error {
		guard let error = error as? InstallerFileSystemError else { return error }
		return switch error {
		case .invalidPath(let path): InstallerError.invalidManifestPath(path)
		case .symbolicLink(let url): InstallerError.symbolicLinkInInstallPath(url)
		case .directoryInUse(let url): InstallerError.installDirectoryInUse(url)
		}
	}

	static func manifestPathKey(_ path: String) -> String {
		path.precomposedStringWithCanonicalMapping.folding(
			options: [.caseInsensitive],
			locale: Locale(identifier: "en_US_POSIX")
		)
	}

}
