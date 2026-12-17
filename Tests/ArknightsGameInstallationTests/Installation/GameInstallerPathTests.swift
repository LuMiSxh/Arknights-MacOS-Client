// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsTestSupport
import Darwin
import Foundation
import Testing

@testable import ArknightsGameInstallation
@testable import ArknightsInfrastructure

struct GameInstallerPathTests {
	private let installer = makeInstaller(GameManifest(source: "payload", file: []))

	@Test
	func manifestRejectsUnsafePathComponents() throws {
		for path in [
			"", "/", "//", "//../game.dat", "//bin//game.dat", "bin//game.dat",
			"bin/game.dat/", ".", "../game.dat", "bin/../game.dat",
			"bin\\game.dat", "bin/game\n.dat",
		] {
			#expect(throws: InstallerError.self) {
				_ = try GameInstaller.safeRelativePath(path)
			}
		}

		// Official manifests prefix paths with one slash, and occasionally repeat it.
		#expect(try GameInstaller.safeRelativePath("/bin/game.dat") == "bin/game.dat")
		#expect(try GameInstaller.safeRelativePath("//bin/game.dat") == "bin/game.dat")
		_ = try validateManifest(
			GameManifest(
				source: "/Arknights_JP-36.7.23-game",
				file: [ManifestFile(path: "/Arknights.exe", hash: "0", size: "0")]
			))

		let invalidFileSets: [[String]] = [
			["bin/Game.dat", "BIN/game.dat"],
			["assets", "assets/image.png"],
			["assets", "assets-foo", "assets/image.png"],
			["foo", "foo.part"],
			["foo", "foo.part/content"],
			[AppConstants.Game.installedStateFileName],
			[AppConstants.Game.installedStateFileName + "/content"],
			["bin/\(AppConstants.Game.installerStagingDirectoryName)/content"],
		]
		for paths in invalidFileSets {
			#expect(throws: InstallerError.self) {
				_ = try validateManifest(makeManifest(paths: paths))
			}
		}
	}

	@Test
	func manifestDeduplicatesIdenticalEntriesAndRejectsConflictingDuplicates() throws {
		let validated = try validateManifest(
			GameManifest(
				source: "/Arknights_EN-043.0.0-game",
				file: [
					ManifestFile(path: "//Arknights.exe", hash: "123", size: "675304"),
					ManifestFile(path: "//Data/app.bin", hash: "456", size: "128"),
					ManifestFile(path: "/Arknights.exe", hash: "123", size: "675304"),
					ManifestFile(path: "/Data/extra.bin", hash: "789", size: "64"),
				]
			)
		)
		#expect(
			validated.file == [
				ManifestFile(path: "/Arknights.exe", hash: "123", size: "675304"),
				ManifestFile(path: "/Data/app.bin", hash: "456", size: "128"),
				ManifestFile(path: "/Data/extra.bin", hash: "789", size: "64"),
			]
		)

		let conflictingSets: [[ManifestFile]] = [
			[
				ManifestFile(path: "//Arknights.exe", hash: "123", size: "675304"),
				ManifestFile(path: "/Arknights.exe", hash: "999", size: "675304"),
			],
			[
				ManifestFile(path: "//Arknights.exe", hash: "123", size: "675304"),
				ManifestFile(path: "/Arknights.exe", hash: "123", size: "675305"),
			],
			[
				ManifestFile(path: "//Arknights.exe", hash: "123", size: "675304"),
				ManifestFile(path: "/arknights.exe", hash: "123", size: "675304"),
			],
		]
		for files in conflictingSets {
			#expect(throws: InstallerError.self) {
				_ = try validateManifest(
					GameManifest(source: "/Arknights_EN-043.0.0-game", file: files))
			}
		}
	}

	enum UnsafeLink: CaseIterable {
		case symlinkedSourceDirectory
		case symlinkedPartialFile
		case symlinkedDestinationFile
		case hardLinkedPartialFile
	}

	@Test(arguments: UnsafeLink.allCases)
	func installerRejectsSymbolicPartialFileWithoutTouchingItsTarget(
		link: UnsafeLink
	) async throws {
		let fileManager = FileManager.default
		let temporary = try TemporaryDirectory("GameInstallerPathTests")
		defer { temporary.remove() }
		let root = temporary.url.appending(path: "install", directoryHint: .isDirectory)
		let outside = temporary.url.appending(path: "outside")
		let binDirectory = root.appending(path: "bin", directoryHint: .isDirectory)
		let sentinel = Data("outside".utf8)
		var manifest = GameManifest(
			source: "payload",
			file: [ManifestFile(path: "bin/game.dat", hash: "0", size: "0")]
		)
		var rejectedName = "game.dat"
		var untouched = outside
		switch link {
		case .symlinkedSourceDirectory:
			try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
			try fileManager.createDirectory(at: outside, withIntermediateDirectories: true)
			try fileManager.createSymbolicLink(at: binDirectory, withDestinationURL: outside)
			rejectedName = "bin"
			untouched = outside.appending(path: "game.dat")
		case .symlinkedPartialFile:
			try fileManager.createDirectory(at: binDirectory, withIntermediateDirectories: true)
			try sentinel.write(to: outside)
			try fileManager.createSymbolicLink(
				at: binDirectory.appending(path: "game.dat.part"), withDestinationURL: outside)
			rejectedName = "game.dat.part"
		case .symlinkedDestinationFile:
			try fileManager.createDirectory(at: binDirectory, withIntermediateDirectories: true)
			try sentinel.write(to: outside)
			try fileManager.createSymbolicLink(
				at: binDirectory.appending(path: "game.dat"), withDestinationURL: outside)
		case .hardLinkedPartialFile:
			try fileManager.createDirectory(at: binDirectory, withIntermediateDirectories: true)
			try sentinel.write(to: outside)
			try fileManager.linkItem(at: outside, to: binDirectory.appending(path: "game.dat.part"))
			manifest = GameManifest(
				source: "payload",
				file: [ManifestFile(path: "bin/game.dat", hash: "0", size: "16")]
			)
			rejectedName = "game.dat.part"
		}
		let installer = makeInstaller(manifest)

		do {
			_ = try await installer.install(
				configuration: installerTestConfiguration, region: .global, into: root,
				progress: { _ in })
			Issue.record("Expected \(link) to be rejected")
		} catch InstallerError.symbolicLinkInInstallPath(let url) {
			#expect(link != .hardLinkedPartialFile)
			#expect(url.lastPathComponent == rejectedName)
		} catch InstallerError.unsafeInstallerTemporaryFile(let url) {
			#expect(link == .hardLinkedPartialFile)
			#expect(url.lastPathComponent == rejectedName)
		} catch {
			Issue.record("Unexpected installer error: \(error)")
		}
		if link == .symlinkedSourceDirectory {
			#expect(!fileManager.fileExists(atPath: untouched.path))
		} else {
			#expect(try Data(contentsOf: untouched) == sentinel)
		}
	}

	/// BoundedFileReader refuses symbolic links and oversized files, and does not block on a FIFO
	/// without a writer.
	@Test(.timeLimit(.minutes(1)))
	func boundedReaderRejectsUnsafeFilesWithoutBlocking() throws {
		let temporary = try TemporaryDirectory("GameInstallerPathTests")
		defer { temporary.remove() }
		let target = temporary.url.appending(path: "target")
		let link = temporary.url.appending(path: "link")
		try Data(repeating: 0, count: 16).write(to: target)
		try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
		#expect(throws: BoundedFileReadError.self) {
			_ = try BoundedFileReader.readRegularFile(at: target, maximumBytes: 8)
		}
		// The open refuses the link itself instead of following it.
		#expect(throws: POSIXError.self) {
			_ = try BoundedFileReader.readRegularFile(at: link, maximumBytes: 32)
		}

		// A FIFO without a writer is rejected without blocking the reader.
		let fifo = temporary.url.appending(path: "fifo")
		guard mkfifo(fifo.path, 0o600) == 0 else {
			throw POSIXError(.init(rawValue: errno) ?? .EIO)
		}
		#expect(throws: BoundedFileReadError.self) {
			_ = try BoundedFileReader.readRegularFile(at: fifo, maximumBytes: 32)
		}
	}

	private func validateManifest(_ manifest: GameManifest) throws -> GameManifest {
		let temporary = try TemporaryDirectory("GameInstallerPathTests")
		defer { temporary.remove() }
		return try withInstallLease(at: temporary.url) { lease in
			try installer.validateManifest(manifest, in: lease.directory)
		}
	}

	private func makeManifest(paths: [String]) -> GameManifest {
		GameManifest(
			source: "payload",
			file: paths.map { ManifestFile(path: $0, hash: "0", size: "0") }
		)
	}
}

private func makeInstaller(_ manifest: GameManifest) -> GameInstaller {
	let baseURL = URL(string: "https://download.yo-star.com")!
	return GameInstaller(
		api: InstallerAPI(
			manifest: manifest,
			cdn: CDNConfiguration(primaryCdn: baseURL, backUpCdn: baseURL)
		),
		compatibilityManager: GameCompatibilityManager()
	)
}
