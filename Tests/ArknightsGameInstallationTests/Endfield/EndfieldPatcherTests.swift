// SPDX-License-Identifier: MPL-2.0

import ArknightsInfrastructure
import ArknightsTestSupport
import CryptoKit
import Foundation
import Testing

@testable import ArknightsGameInstallation

@Suite("Endfield patcher")
struct EndfieldPatcherTests {
	/// A hand-built HDIFF13 diff without covers: the new data is stored verbatim behind one
	/// zero-run control byte, so no diff encoder is needed. New data stays under 32 bytes, so
	/// every size encodes as a single byte.
	private static func uncompressedDiff(oldSize: Int, newData: Data) -> Data {
		var diff = Data("HDIFF13&".utf8)
		diff.append(0)
		let size = UInt8(newData.count)
		diff.append(contentsOf: [size, UInt8(oldSize), 0, 0, 0, 1, 0, 0, 0, size, 0])
		diff.append(size - 1)
		diff.append(newData)
		return diff
	}

	@Test
	func appliesDeletesReplacementsAndDiffsUnderVfsPatchAndVerifies() async throws {
		let temp = try TemporaryDirectory("EndfieldPatcherTests")
		defer { temp.remove() }
		let gameDir = temp.url.appending(path: "game", directoryHint: .isDirectory)
		let patchDir = temp.url.appending(path: "patch", directoryHint: .isDirectory)
		let vfs = patchDir.appending(
			path: "vfs_files/vfs_patch/Bundles", directoryHint: .isDirectory)
		try FileManager.default.createDirectory(
			at: gameDir.appending(path: "Bundles"), withIntermediateDirectories: true)
		try FileManager.default.createDirectory(at: vfs, withIntermediateDirectories: true)

		try Data("old".utf8).write(to: gameDir.appending(path: "obsolete.dat"))
		try Data("obsolete.dat\n".utf8).write(to: patchDir.appending(path: "delete_files.txt"))
		let replacement = Data("updated-bundle".utf8)
		try replacement.write(to: vfs.appending(path: "main.bin"))
		let oldBase = Data("old-content".utf8)
		let patched = Data("new payload".utf8)
		try oldBase.write(to: gameDir.appending(path: "Bundles/base.bin"))
		try Self.uncompressedDiff(oldSize: oldBase.count, newData: patched)
			.write(to: vfs.appending(path: "base.bin.hdiff"))

		try await withInstallLease(at: gameDir) { lease in
			try await EndfieldPatcher.applyExtractedPatchDirectory(
				patchRoot: patchDir, gameDirectory: lease.directory,
				verifyEntries: [
					.init(
						path: "Bundles/main.bin",
						md5: Insecure.MD5.hash(data: replacement).hexString, size: 14),
					.init(
						path: "Bundles/base.bin",
						md5: Insecure.MD5.hash(data: patched).hexString, size: 11),
				])
		}
		#expect(
			!FileManager.default.fileExists(atPath: gameDir.appending(path: "obsolete.dat").path))
		#expect(try Data(contentsOf: gameDir.appending(path: "Bundles/main.bin")) == replacement)
		#expect(try Data(contentsOf: gameDir.appending(path: "Bundles/base.bin")) == patched)
	}

	@Test
	func rejectsCorruptDiffAndDiffLargerThanAllowed() async throws {
		let temp = try TemporaryDirectory("EndfieldPatcherDiffTests")
		defer { temp.remove() }
		let old = temp.url.appending(path: "old.bin")
		let out = temp.url.appending(path: "new.bin")
		try Data("old-content".utf8).write(to: old)

		let corrupt = temp.url.appending(path: "bad.hdiff")
		try Data("not-an-hdiff".utf8).write(to: corrupt)
		await #expect(throws: EndfieldInstallError.self) {
			try await EndfieldPatcher.applyBinaryDiff(
				oldFile: old, diffFile: corrupt, destination: out, maximumNewSize: 1024)
		}

		let valid = temp.url.appending(path: "ok.hdiff")
		try Self.uncompressedDiff(oldSize: 11, newData: Data("new payload".utf8)).write(to: valid)
		await #expect(throws: EndfieldInstallError.self) {
			try await EndfieldPatcher.applyBinaryDiff(
				oldFile: old, diffFile: valid, destination: out, maximumNewSize: 5)
		}
		#expect(
			try FileManager.default.contentsOfDirectory(atPath: temp.url.path).sorted()
				== ["bad.hdiff", "ok.hdiff", "old.bin"])
	}

	@Test(arguments: [
		"not json",
		#"{"path": "a.bin", "md5": "nothex"}"#,
		#"{"path": "a.bin", "md5": "0123456789abcdef0123456789abcdef", "size": -1}"#,
	])
	func malformedVerifyManifestThrowsInsteadOfSkippingTheLine(line: String) {
		#expect(throws: EndfieldInstallError.self) {
			_ = try EndfieldPatcher.parseVerifyManifest(Data(line.utf8))
		}
	}
}
