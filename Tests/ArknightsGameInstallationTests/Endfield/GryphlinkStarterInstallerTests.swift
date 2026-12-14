// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsGameInstallation

@Suite("GRYPHLINK starter installer")
struct GryphlinkStarterInstallerTests {
	@Test
	func installsArchiveContainingGamesExeAndRejectsOneWithout() async throws {
		let temp = try TemporaryDirectory("GryphlinkInstallerTests")
		defer { temp.remove() }
		let prefix = temp.url.appending(path: "prefix", directoryHint: .isDirectory)
		let targetDir = AppPaths.endfieldGryphlinkDirectory(in: prefix)
			.appending(path: "1.6.0", directoryHint: .isDirectory)

		let missing = temp.url.appending(path: "missing.zip")
		try ZipFixture.archive([.init(name: "Qt6Core.dll", data: Data("dll".utf8))]).write(
			to: missing)
		await #expect(throws: EndfieldInstallError.self) {
			try await GryphlinkStarterInstaller.extractValidatedLauncherArchive(
				missing, to: targetDir)
		}

		let archiveURL = temp.url.appending(path: "launcher.zip")
		try ZipFixture.archive([
			.init(name: "Games.exe", data: Data("MZ-fake-games".utf8)),
			.init(name: "Qt6Core.dll", data: Data("dll".utf8)),
		]).write(to: archiveURL)
		try await GryphlinkStarterInstaller.extractValidatedLauncherArchive(
			archiveURL, to: targetDir)
		#expect(
			GryphlinkStarterInstaller.installedWindowsStarterPath(in: prefix)
				== "C:\\Program Files\\GRYPHLINK\\1.6.0\\Games.exe")
	}
}
