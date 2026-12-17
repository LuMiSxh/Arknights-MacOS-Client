// SPDX-License-Identifier: MPL-2.0

import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsGameRuntime

@Test
func winePrefixUsesOnlyIsolatedFoldersAndGameDrive() throws {
	let fileManager = FileManager.default
	let temporary = try TemporaryDirectory("WinePrefixConfiguratorTests")
	defer { temporary.remove() }
	let root = temporary.url

	let prefix = root.appending(path: "prefix", directoryHint: .isDirectory)
	let dosDevices = prefix.appending(path: "dosdevices", directoryHint: .isDirectory)
	let userDirectory = prefix.appending(
		path: "drive_c/users/tester",
		directoryHint: .isDirectory
	)
	let crossoverUserDirectory = prefix.appending(
		path: "drive_c/users/crossover",
		directoryHint: .isDirectory
	)
	let hostDocuments = root.appending(path: "Host Documents", directoryHint: .isDirectory)
	let gameDirectory = root.appending(path: "Game", directoryHint: .isDirectory)
	let runtimeRoot = root.appending(path: "Runtime", directoryHint: .isDirectory)
	try fileManager.createDirectory(at: dosDevices, withIntermediateDirectories: true)
	try fileManager.createDirectory(at: userDirectory, withIntermediateDirectories: true)
	try fileManager.createDirectory(
		at: crossoverUserDirectory,
		withIntermediateDirectories: true
	)
	try fileManager.createDirectory(at: hostDocuments, withIntermediateDirectories: true)
	try fileManager.createDirectory(at: gameDirectory, withIntermediateDirectories: true)
	try fileManager.createSymbolicLink(
		at: dosDevices.appending(path: "c:"),
		withDestinationURL: prefix.appending(path: "drive_c")
	)
	try fileManager.createSymbolicLink(
		at: dosDevices.appending(path: "z:"),
		withDestinationURL: URL(filePath: "/")
	)
	try Data("host mapping".utf8).write(to: dosDevices.appending(path: "h:"))
	let music = userDirectory.appending(path: "Music", directoryHint: .isDirectory)
	try fileManager.createDirectory(at: music, withIntermediateDirectories: true)
	let savedFile = music.appending(path: "saved.txt")
	try Data("saved".utf8).write(to: savedFile)
	try fileManager.createSymbolicLink(
		at: userDirectory.appending(path: "Documents"),
		withDestinationURL: hostDocuments
	)
	try fileManager.createSymbolicLink(
		at: crossoverUserDirectory.appending(path: "Downloads"),
		withDestinationURL: hostDocuments
	)

	try WinePrefixConfigurator().configure(
		prefixDirectory: prefix,
		gameDirectory: gameDirectory,
		logsDirectory: root.appending(path: "Logs", directoryHint: .isDirectory),
		runtimeRoot: runtimeRoot,
		userName: "tester"
	)
	let gameDrive = dosDevices.appending(path: "g:")
	let originalFileNumber =
		try fileManager.attributesOfItem(atPath: gameDrive.path)[
			.systemFileNumber
		] as? NSNumber
	try WinePrefixConfigurator().configure(
		prefixDirectory: prefix,
		gameDirectory: gameDirectory,
		logsDirectory: root.appending(path: "Logs", directoryHint: .isDirectory),
		runtimeRoot: runtimeRoot,
		userName: "tester"
	)
	let preservedFileNumber =
		try fileManager.attributesOfItem(atPath: gameDrive.path)[
			.systemFileNumber
		] as? NSNumber

	#expect(fileManager.fileExists(atPath: dosDevices.appending(path: "c:").path))
	#expect(fileManager.fileExists(atPath: savedFile.path))
	#expect(preservedFileNumber == originalFileNumber)
	#expect(!fileManager.fileExists(atPath: dosDevices.appending(path: "z:").path))
	#expect(!fileManager.fileExists(atPath: dosDevices.appending(path: "h:").path))
	#expect(
		try fileManager.destinationOfSymbolicLink(
			atPath: dosDevices.appending(path: "g:").path
		) == gameDirectory.path
	)
	// R: and P: keep Wine's own paths off the host path, whose folder names Windows rules may alter.
	#expect(
		try fileManager.destinationOfSymbolicLink(
			atPath: dosDevices.appending(path: "r:").path
		) == runtimeRoot.path
	)
	#expect(
		try fileManager.destinationOfSymbolicLink(
			atPath: dosDevices.appending(path: "p:").path
		) == prefix.path
	)
	for profileDirectory in [userDirectory, crossoverUserDirectory] {
		for folderName in ["Desktop", "Documents", "Downloads", "Music", "Pictures", "Videos"] {
			let folder = profileDirectory.appending(
				path: folderName,
				directoryHint: .isDirectory
			)
			#expect(fileManager.fileExists(atPath: folder.path))
			#expect((try? fileManager.destinationOfSymbolicLink(atPath: folder.path)) == nil)
		}
	}
}
