// SPDX-License-Identifier: MPL-2.0

import Darwin
import Foundation

// Points the prefix's drives at the launcher-owned folders and isolates Wine's shell folders, so
// this Windows environment never touches the user's real files.
struct WinePrefixConfigurator {
	// Wine defaults these to symlinks into the real macOS home folder. Replacing them with
	// plain empty directories keeps the game and its Windows apps from ever seeing (or
	// writing into) the user's actual Desktop/Documents/etc.
	private let isolatedShellFolders = [
		"Desktop", "Documents", "Downloads", "Music", "Pictures", "Videos",
	]

	func configure(
		prefixDirectory: URL,
		gameDirectory: URL,
		logsDirectory: URL,
		runtimeRoot: URL,
		fileManager: FileManager = .default,
		userName: String = NSUserName()
	) throws {
		try linkDrives(
			prefixDirectory: prefixDirectory,
			gameDirectory: gameDirectory,
			logsDirectory: logsDirectory,
			runtimeRoot: runtimeRoot,
			fileManager: fileManager
		)
		let usersDirectory = prefixDirectory.appending(
			path: "drive_c/users",
			directoryHint: .isDirectory
		)
		// The runtime's own prefix seeding sometimes creates a "crossover" profile
		// regardless of the host username, so both are isolated to be safe.
		for profileName in Set([userName, "crossover"]) {
			let userDirectory = usersDirectory.appending(
				path: profileName,
				directoryHint: .isDirectory
			)
			for folderName in isolatedShellFolders {
				let folder = userDirectory.appending(
					path: folderName,
					directoryHint: .isDirectory
				)
				do {
					_ = try fileManager.destinationOfSymbolicLink(atPath: folder.path)
					try fileManager.removeItem(at: folder)
				} catch {
					guard Self.isMissingOrNotSymbolicLink(error) else { throw error }
					// The folder is absent or already a regular directory.
				}
				if !fileManager.fileExists(atPath: folder.path) {
					try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
				}
			}
		}
	}

	/// Leaves `C:` and the launcher drives, and removes every other drive Wine created.
	///
	/// Wine hands a path outside every drive to Windows code as `\??\unix\…`, and Windows path
	/// rules strip a trailing dot from each folder name, so a home folder such as `/Users/name.`
	/// breaks its own library and profile paths. `R:` (runtime) and `P:` (prefix) give those paths
	/// a drive, so Wine never builds a `\??\unix` path through the user's folders. Run it before
	/// the first `wineboot`, which already needs them.
	func linkDrives(
		prefixDirectory: URL,
		gameDirectory: URL,
		logsDirectory: URL,
		runtimeRoot: URL,
		fileManager: FileManager = .default
	) throws {
		let dosDevices = prefixDirectory.appending(path: "dosdevices", directoryHint: .isDirectory)
		let driveC = prefixDirectory.appending(path: "drive_c", directoryHint: .isDirectory)
		try fileManager.createDirectory(at: dosDevices, withIntermediateDirectories: true)
		try fileManager.createDirectory(at: driveC, withIntermediateDirectories: true)
		try fileManager.createDirectory(at: logsDirectory, withIntermediateDirectories: true)
		let drives = [
			"g:": gameDirectory, "l:": logsDirectory, "r:": runtimeRoot, "p:": prefixDirectory,
		]
		var hasDriveC = false
		for device in try fileManager.contentsOfDirectory(
			at: dosDevices, includingPropertiesForKeys: nil
		) {
			let name = device.lastPathComponent.lowercased()
			if name == "c:" {
				hasDriveC = true
				continue
			}
			if let destination = drives[name],
				try symbolicLink(at: device, pointsTo: destination, fileManager: fileManager)
			{
				continue
			}
			try fileManager.removeItem(at: device)
		}
		if !hasDriveC {
			try fileManager.createSymbolicLink(
				atPath: dosDevices.appending(path: "c:").path, withDestinationPath: "../drive_c")
		}
		for (name, destination) in drives {
			let drive = dosDevices.appending(path: name)
			if try !symbolicLink(at: drive, pointsTo: destination, fileManager: fileManager) {
				try removeItemIfPresent(at: drive, fileManager: fileManager)
				try fileManager.createSymbolicLink(at: drive, withDestinationURL: destination)
			}
		}
	}

	private func symbolicLink(
		at link: URL,
		pointsTo destination: URL,
		fileManager: FileManager
	) throws -> Bool {
		let current: String
		do {
			current = try fileManager.destinationOfSymbolicLink(atPath: link.path)
		} catch {
			guard Self.isMissingOrNotSymbolicLink(error) else { throw error }
			return false
		}
		let currentURL =
			current.hasPrefix("/")
			? URL(filePath: current)
			: link.deletingLastPathComponent().appending(path: current)
		return currentURL.standardizedFileURL.path == destination.standardizedFileURL.path
	}

	private func removeItemIfPresent(at url: URL, fileManager: FileManager) throws {
		do {
			_ = try fileManager.attributesOfItem(atPath: url.path)
			try fileManager.removeItem(at: url)
		} catch let error as CocoaError
			where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile
		{
			return
		}
	}

	private static func isMissingOrNotSymbolicLink(_ error: any Error) -> Bool {
		var current: NSError? = error as NSError
		while let candidate = current {
			let posix =
				candidate.domain == NSPOSIXErrorDomain
				&& (candidate.code == Int(EINVAL) || candidate.code == Int(ENOENT))
			let cocoa =
				candidate.domain == NSCocoaErrorDomain
				&& (candidate.code == CocoaError.fileNoSuchFile.rawValue
					|| candidate.code == CocoaError.fileReadNoSuchFile.rawValue)
			if posix || cocoa { return true }
			current = candidate.userInfo[NSUnderlyingErrorKey] as? NSError
		}
		return false
	}
}
