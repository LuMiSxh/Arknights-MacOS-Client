// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsGameInstallation

@Suite
struct GameInstallerObsoleteFilesTests {
	private let fileManager = FileManager.default

	@Test
	func updateRemovesFilesTheNewManifestDroppedAndKeepsGameData() async throws {
		let fixture = try InstallerFixture.make(body: Data("game".utf8))
		defer { fixture.remove() }
		fixture.route.handler = { request in
			(makeHTTPResponse(url: request.url!, status: 200), Data("game".utf8))
		}
		let obsoleteResource = try write(
			Data("old".utf8),
			to: fixture.directory.appending(
				path: "Arknights_Data/StreamingAssets/AB/Windows/old.bundle.ab"))
		let obsoleteBinary = try write(
			Data("dll".utf8), to: fixture.directory.appending(path: "old.dll"))
		let gameDownload = try write(
			Data("download".utf8),
			to: fixture.directory.appending(
				path: "Arknights_Data/PersistentData/Bundles/downloaded.ab"))
		let gameLog = try write(
			Data("log".utf8), to: fixture.directory.appending(path: "CrashSightLog/error.log"))
		let gameDatabase = try write(
			Data("db".utf8), to: fixture.directory.appending(path: "failedlog.db"))
		try writeState(
			in: fixture.directory,
			files: [
				fixture.item,
				ManifestFile(
					path: "Arknights_Data/StreamingAssets/AB/Windows/old.bundle.ab",
					hash: "1", size: "3"),
				ManifestFile(path: "old.dll", hash: "2", size: "3"),
				ManifestFile(
					path: "Arknights_Data/PersistentData/Bundles/downloaded.ab",
					hash: "3", size: "8"),
				ManifestFile(path: "CrashSightLog/error.log", hash: "4", size: "3"),
			],
			cleanupVersion: nil
		)

		_ = try await fixture.install()

		#expect(!fileManager.fileExists(atPath: obsoleteResource.path))
		#expect(!fileManager.fileExists(atPath: obsoleteBinary.path))
		#expect(fileManager.fileExists(atPath: fixture.destination.path))
		#expect(try Data(contentsOf: gameDownload) == Data("download".utf8))
		#expect(try Data(contentsOf: gameLog) == Data("log".utf8))
		#expect(try Data(contentsOf: gameDatabase) == Data("db".utf8))
		#expect(
			try readState(in: fixture.directory).obsoleteFileCleanupVersion
				== AppConstants.Game.obsoleteFileCleanupVersion)
	}

	@Test
	func updateKeepsHotUpdateBundlesThatOnlyTheGameIndexReferences() async throws {
		let fixture = try InstallerFixture.make(body: Data("game".utf8))
		defer { fixture.remove() }
		fixture.route.handler = { request in
			(makeHTTPResponse(url: request.url!, status: 200), Data("game".utf8))
		}
		_ = try await fixture.install()
		let resources = fixture.directory.appending(
			path: GameInstallLayout.resourceDirectory, directoryHint: .isDirectory)
		let stale = try write(Data("stale".utf8), to: resources.appending(path: "stale.ab"))
		let stalePartial = try write(
			Data("partial".utf8), to: resources.appending(path: "stale.ab.part"))
		let hot = try write(Data("hot".utf8), to: resources.appending(path: "hot.ab"))
		let index = try write(
			Data(#"{"abInfos":[{"name":"hot.ab"}]}"#.utf8),
			to: resources.appending(path: GameInstallLayout.hotUpdateIndex))
		let download = try write(
			Data("download".utf8),
			to: fixture.directory.appending(
				path: "Arknights_Data/PersistentData/Bundles/downloaded.ab"))

		_ = try await fixture.install()

		#expect(!fileManager.fileExists(atPath: stale.path))
		#expect(!fileManager.fileExists(atPath: stalePartial.path))
		#expect(try Data(contentsOf: hot) == Data("hot".utf8))
		#expect(try Data(contentsOf: index) == Data(#"{"abInfos":[{"name":"hot.ab"}]}"#.utf8))
		#expect(try Data(contentsOf: download) == Data("download".utf8))
	}

	@Test
	func persistentResourceListRemovesStreamingCopiesThatPersistentDataOverrides() async throws {
		let fixture = try InstallerFixture.make(body: Data("game".utf8))
		defer { fixture.remove() }
		fixture.route.handler = { request in
			(makeHTTPResponse(url: request.url!, status: 200), Data("game".utf8))
		}
		_ = try await fixture.install()
		let resources = fixture.directory.appending(
			path: GameInstallLayout.resourceDirectory, directoryHint: .isDirectory)
		let overridden = try write(
			Data("old".utf8), to: resources.appending(path: "overridden.ab"))
		let fallback = try write(
			Data("fallback".utf8), to: resources.appending(path: "fallback.ab"))
		let persistent = try write(
			Data("new".utf8),
			to: fixture.directory.appending(
				path: "Arknights_Data/PersistentData/Bundles/overridden.ab"))
		let list = try write(
			Data(
				#"{"abInfos":[{"name":"overridden.ab"},{"name":"fallback.ab"}]}"#.utf8
			),
			to: fixture.directory.appending(
				path: "Arknights_Data/PersistentData/Bundles/persistent_res_list.json"))

		_ = try await fixture.install()

		#expect(!fileManager.fileExists(atPath: overridden.path))
		#expect(try Data(contentsOf: fallback) == Data("fallback".utf8))
		#expect(try Data(contentsOf: persistent) == Data("new".utf8))
		#expect(fileManager.fileExists(atPath: list.path))
	}

	@Test
	func updateLeavesTheResourceTreeAloneWhenTheGameIndexIsUnreadable() async throws {
		let fixture = try InstallerFixture.make(body: Data("game".utf8))
		defer { fixture.remove() }
		fixture.route.handler = { request in
			(makeHTTPResponse(url: request.url!, status: 200), Data("game".utf8))
		}
		_ = try await fixture.install()
		let resources = fixture.directory.appending(
			path: GameInstallLayout.resourceDirectory, directoryHint: .isDirectory)
		let stale = try write(Data("stale".utf8), to: resources.appending(path: "stale.ab"))
		let corrupt = try write(
			Data("{".utf8),
			to: resources.appending(path: GameInstallLayout.hotUpdateIndex))

		_ = try await fixture.install()

		#expect(try Data(contentsOf: stale) == Data("stale".utf8))
		#expect(try Data(contentsOf: corrupt) == Data("{".utf8))
		#expect(try readState(in: fixture.directory).obsoleteFileCleanupVersion == nil)
	}

	@Test
	func cleanupMigrationRemovesLegacyLeftoversOnceAndKeepsDownloads() async throws {
		let fixture = try InstallerFixture.make(body: Data("game".utf8))
		defer { fixture.remove() }
		let resources = fixture.directory.appending(
			path: GameInstallLayout.resourceDirectory, directoryHint: .isDirectory)
		let stale = try write(Data("stale".utf8), to: resources.appending(path: "stale.ab"))
		let download = try write(
			Data("download".utf8),
			to: fixture.directory.appending(
				path: "Arknights_Data/PersistentData/Bundles/downloaded.ab"))
		try writeState(in: fixture.directory, files: [fixture.item], cleanupVersion: nil)

		let first = try await fixture.installer.cleanObsoleteFiles(in: fixture.directory)

		#expect(first?.files == 1)
		#expect(first?.failures == 0)
		#expect(!fileManager.fileExists(atPath: stale.path))
		#expect(try Data(contentsOf: download) == Data("download".utf8))
		#expect(
			try readState(in: fixture.directory).obsoleteFileCleanupVersion
				== AppConstants.Game.obsoleteFileCleanupVersion)

		let second = try await fixture.installer.cleanObsoleteFiles(in: fixture.directory)
		#expect(second == nil)
	}

	@Test
	func cleanupMigrationWaitsWhileADownloadIsUnfinished() async throws {
		let fixture = try InstallerFixture.make(body: Data("game".utf8))
		defer { fixture.remove() }
		let resources = fixture.directory.appending(
			path: GameInstallLayout.resourceDirectory, directoryHint: .isDirectory)
		let promoted = try write(Data("new".utf8), to: resources.appending(path: "new.ab"))
		let partial = try write(Data("ne".utf8), to: resources.appending(path: "next.ab.part"))
		try writeState(in: fixture.directory, files: [fixture.item], cleanupVersion: nil)

		let removal = try await fixture.installer.cleanObsoleteFiles(in: fixture.directory)

		#expect(removal == nil)
		#expect(try Data(contentsOf: promoted) == Data("new".utf8))
		#expect(try Data(contentsOf: partial) == Data("ne".utf8))
		#expect(try readState(in: fixture.directory).obsoleteFileCleanupVersion == nil)
	}

	@Test
	func cleanupMigrationWaitsWhenAFileArrivedAfterTheStateWasWritten() async throws {
		let fixture = try InstallerFixture.make(body: Data("game".utf8))
		defer { fixture.remove() }
		let resources = fixture.directory.appending(
			path: GameInstallLayout.resourceDirectory, directoryHint: .isDirectory)
		let stale = try write(Data("stale".utf8), to: resources.appending(path: "stale.ab"))
		try writeState(in: fixture.directory, files: [fixture.item], cleanupVersion: nil)
		// An interrupted update can clone a file from another region, which keeps its old date.
		let promoted = try write(Data("new".utf8), to: resources.appending(path: "new.ab"))
		try fileManager.setAttributes(
			[.modificationDate: Date(timeIntervalSince1970: 0)], ofItemAtPath: promoted.path)

		let removal = try await fixture.installer.cleanObsoleteFiles(in: fixture.directory)

		#expect(removal == nil)
		#expect(try Data(contentsOf: promoted) == Data("new".utf8))
		#expect(try Data(contentsOf: stale) == Data("stale".utf8))
		#expect(try readState(in: fixture.directory).obsoleteFileCleanupVersion == nil)
	}

	private func write(_ data: Data, to url: URL) throws -> URL {
		try fileManager.createDirectory(
			at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
		try data.write(to: url)
		return url
	}

	private func writeState(
		in directory: URL,
		files: [ManifestFile],
		cleanupVersion: Int?
	) throws {
		let state = InstalledState(
			version: "1.0.0",
			basis: "manifest.json",
			source: "official",
			installedAt: Date(),
			files: files,
			obsoleteFileCleanupVersion: cleanupVersion
		)
		let encoder = JSONEncoder()
		encoder.dateEncodingStrategy = .iso8601
		try encoder.encode(state).write(
			to: directory.appending(path: AppConstants.Game.installedStateFileName))
	}

	private func readState(in directory: URL) throws -> InstalledState {
		let decoder = JSONDecoder()
		decoder.dateDecodingStrategy = .iso8601
		return try decoder.decode(
			InstalledState.self,
			from: Data(
				contentsOf: directory.appending(
					path: AppConstants.Game.installedStateFileName))
		)
	}
}
