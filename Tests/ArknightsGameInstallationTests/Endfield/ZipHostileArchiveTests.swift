// SPDX-License-Identifier: MPL-2.0

import ArknightsInfrastructure
import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsGameInstallation

@Suite("Endfield ZIP extraction")
struct ZipHostileArchiveTests {
	@Test(arguments: [
		"../escape.txt", "/etc/passwd", "C:\\Windows\\win.ini", "sub/./file.txt", "sub//file.txt",
	])
	func rejectsUnsafeEntryPaths(path: String) {
		#expect(throws: EndfieldInstallError.self) {
			_ = try Zip64StreamReader.validatedComponents(for: path)
		}
	}

	enum Hostile: CaseIterable {
		case parentTraversal
		case symlinkEntry
		case symlinkComponent
		case crcMismatch
		case sizeSmallerThanData
		case offsetOverflow

		var files: [ZipFixture.File] {
			let data = Data("payload".utf8)
			return switch self {
			case .parentTraversal: [.init(name: "../escape.txt", data: data)]
			case .symlinkEntry: [.init(name: "link", data: data, unixMode: 0o120777)]
			case .symlinkComponent: [.init(name: "linked/file.txt", data: data)]
			case .crcMismatch: [.init(name: "file.txt", data: data, crcOverride: 0xDEAD_BEEF)]
			case .sizeSmallerThanData: [.init(name: "file.txt", data: data, declaredSize: 3)]
			case .offsetOverflow:
				[.init(name: "file.txt", data: data, zip64Offset: UInt64.max - 10)]
			}
		}

		func accepts(_ error: any Error) -> Bool {
			switch self {
			case .symlinkComponent:
				guard case InstallerError.symbolicLinkInInstallPath = error else { return false }
				return true
			default:
				guard case EndfieldInstallError.invalidArchive = error else { return false }
				return true
			}
		}
	}

	@Test(arguments: Hostile.allCases)
	func hostileArchivesThrowAndLeaveNothingBehind(case hostile: Hostile) async throws {
		let temp = try TemporaryDirectory("EndfieldHostileZip")
		defer { temp.remove() }
		let root = temp.url.appending(path: "root", directoryHint: .isDirectory)
		let outside = temp.url.appending(path: "outside", directoryHint: .isDirectory)
		try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
		try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
		try FileManager.default.createSymbolicLink(
			at: root.appending(path: "linked"), withDestinationURL: outside)
		let archiveURL = temp.url.appending(path: "hostile.zip")
		try ZipFixture.archive(hostile.files).write(to: archiveURL)

		let thrown: (any Error)?
		do {
			try await withInstallLease(at: root) { lease in
				let archive = try await Zip64StreamReader.openLocalArchive(at: archiveURL)
				try await Zip64StreamReader.extractAll(archive, into: lease.directory)
			}
			thrown = nil
		} catch {
			thrown = error
		}

		let error = try #require(thrown)
		#expect(hostile.accepts(error), "unexpected error \(error)")
		let leftovers = try FileManager.default.contentsOfDirectory(atPath: root.path)
			.filter { $0 != "linked" }
		#expect(leftovers.isEmpty, "left \(leftovers)")
		#expect(try FileManager.default.contentsOfDirectory(atPath: outside.path).isEmpty)
		#expect(
			!FileManager.default.fileExists(atPath: temp.url.appending(path: "escape.txt").path))
	}

	@Test
	func centralDirectoryOutsideTheArchiveIsRejected() async {
		var built = ZipFixture.archive([.init(name: "a.txt", data: Data("a".utf8))])
		// EOCD directory offset field points far past the end of the archive.
		let offsetField = built.count - 6
		built.replaceSubrange(offsetField..<(offsetField + 4), with: [0xF0, 0xFF, 0xFF, 0x7F])
		let archive = built
		await #expect(throws: EndfieldInstallError.self) {
			_ = try await Zip64StreamReader.readCentralDirectory(totalSize: Int64(archive.count)) {
				start, end in archive.subdata(in: Int(start)..<Int(end))
			}
		}
	}
}
