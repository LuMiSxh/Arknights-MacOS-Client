// SPDX-License-Identifier: MPL-2.0

import ArknightsInfrastructure
import ArknightsTestSupport
import CryptoKit
import Foundation
import Synchronization
import Testing

@testable import ArknightsGameInstallation

@Suite("Endfield installer")
struct EndfieldInstallerTests {
	private struct Fixture {
		let temp: TemporaryDirectory
		let gameDir: URL
		let downloads: URL
		let stateFile: URL
		let payloadA = ZipFixture.noise(count: 3000, seed: 1)
		let payloadB = ZipFixture.noise(count: 3000, seed: 2)
		let slices: [Data]
		let parts: [EndfieldPart]
		let manifest: EndfieldManifest
		let directory: Zip64StreamReader.CentralDirectory

		init() async throws {
			temp = try TemporaryDirectory("EndfieldInstallerTests")
			gameDir = temp.url.appending(path: "game", directoryHint: .isDirectory)
			downloads = temp.url.appending(path: "downloads", directoryHint: .isDirectory)
			stateFile = temp.url.appending(path: "install-1.0.0.json")
			try FileManager.default.createDirectory(at: gameDir, withIntermediateDirectories: true)
			try FileManager.default.createDirectory(
				at: downloads, withIntermediateDirectories: true)

			let archive = ZipFixture.archive([
				.init(name: "Endfield.exe", data: payloadA),
				.init(name: "Data/config.bin", data: payloadB, deflate: true),
			])
			let cuts = (0...4).map { archive.count * $0 / 4 }
			slices = (0..<4).map { archive.subdata(in: cuts[$0]..<cuts[$0 + 1]) }
			parts = slices.enumerated().map { index, slice in
				EndfieldPart(
					name: "Endfield.zip.00\(index + 1)",
					url: URL(string: "https://beyond.hg-cdn.com/Endfield.zip.00\(index + 1)")!,
					md5: Insecure.MD5.hash(data: slice).hexString,
					size: Int64(slice.count))
			}
			manifest = EndfieldManifest(
				version: "1.0.0", parts: parts,
				installedSize: Int64(payloadA.count + payloadB.count))
			directory = try await Zip64StreamReader.readCentralDirectory(
				totalSize: Int64(archive.count)
			) { start, end in archive.subdata(in: Int(start)..<Int(end)) }
		}

		/// Runs extraction, providing each requested part from `slices` and recording requests.
		/// The part at `failingIndex` throws instead.
		func run(failingIndex: Int? = nil, requested: borrowing Mutex<[String]>) async throws {
			let slices = self.slices
			let parts = self.parts
			try await withInstallLease(at: gameDir) { lease in
				try await EndfieldInstaller().runExtraction(
					manifest: manifest, directory: directory, gameDirectory: lease.directory,
					downloadsDirectory: downloads, stateFile: stateFile,
					providePart: { part, targetDir, _ in
						requested.withLock { $0.append(part.name) }
						guard let index = parts.firstIndex(of: part), index != failingIndex else {
							throw CancellationError()
						}
						try slices[index].write(to: targetDir.appending(path: part.name))
					})
			}
		}

		func expectInstalled() throws {
			#expect(try Data(contentsOf: gameDir.appending(path: "Endfield.exe")) == payloadA)
			#expect(try Data(contentsOf: gameDir.appending(path: "Data/config.bin")) == payloadB)
		}
	}

	@Test
	func extractsAcrossPartsAndDeletesFinishedParts() async throws {
		let fixture = try await Fixture()
		defer { fixture.temp.remove() }
		try await fixture.run(requested: Mutex([]))
		try fixture.expectInstalled()
		for part in fixture.parts {
			#expect(
				!FileManager.default.fileExists(
					atPath: fixture.downloads.appending(path: part.name).path))
		}
	}

	@Test
	func resumesFromSavedStateWithoutRequestingFinishedParts() async throws {
		let fixture = try await Fixture()
		defer { fixture.temp.remove() }
		let first = Mutex<[String]>([])
		await #expect(throws: CancellationError.self) {
			try await fixture.run(failingIndex: 2, requested: first)
		}
		#expect(
			first.withLock { $0 } == ["Endfield.zip.001", "Endfield.zip.002", "Endfield.zip.003"])
		// The first entry was extracted before the interruption.
		#expect(
			try Data(contentsOf: fixture.gameDir.appending(path: "Endfield.exe"))
				== fixture.payloadA)

		let second = Mutex<[String]>([])
		try await fixture.run(requested: second)
		#expect(second.withLock { $0 } == ["Endfield.zip.003", "Endfield.zip.004"])
		try fixture.expectInstalled()
	}

	@Test
	func redownloadsCompletedPartTruncatedAfterInterruption() async throws {
		let fixture = try await Fixture()
		defer { fixture.temp.remove() }
		await #expect(throws: CancellationError.self) {
			try await fixture.run(failingIndex: 2, requested: Mutex([]))
		}
		let kept = fixture.downloads.appending(path: "Endfield.zip.002")
		#expect(FileManager.default.fileExists(atPath: kept.path))
		try Data(fixture.slices[1].prefix(10)).write(to: kept)

		let second = Mutex<[String]>([])
		try await fixture.run(requested: second)
		#expect(
			second.withLock { $0 } == ["Endfield.zip.002", "Endfield.zip.003", "Endfield.zip.004"])
		try fixture.expectInstalled()
	}

	@Test
	func discardsSavedStateBuiltForDifferentParts() async throws {
		let fixture = try await Fixture()
		defer { fixture.temp.remove() }
		let stale = EndfieldInstaller.InstallState(
			parts: [EndfieldPartSignature(name: "old.001", md5: "x", size: 1)],
			completed: [0, 1, 2, 3], deleted: [0, 1, 2, 3], extracted: [0, 1])
		try JSONEncoder().encode(stale).write(to: fixture.stateFile)

		let requested = Mutex<[String]>([])
		try await fixture.run(requested: requested)
		#expect(requested.withLock { $0.count } == 4)
		try fixture.expectInstalled()
	}
}
