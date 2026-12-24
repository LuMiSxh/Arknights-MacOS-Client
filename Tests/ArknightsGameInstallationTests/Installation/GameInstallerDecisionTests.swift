// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation
import Testing

@testable import ArknightsGameInstallation

private func manifestFile(hash: String = "1", size: String = "10") -> ManifestFile {
	ManifestFile(path: "bin/Arknights.exe", hash: hash, size: size)
}

@Test
func needsDownloadUsesSizeAndPreviousManifestBeforeHashing() {
	let md5 = "4D15BACB8E34481CE1AECEE42687C111"
	// Manifest hash, previous hash, size on disk, repair, hash on disk, expected, hash calls.
	let cases: [(String, String?, Int64?, Bool, String, Bool, Int)] = [
		("1", "1", nil, false, "1", true, 0),
		("1", "1", 9, false, "1", true, 0),
		("2", "1", 10, false, "1", true, 1),
		// An interrupted update already replaced this file.
		("2", "1", 10, false, "2", false, 1),
		("1", "1", 10, false, "1", false, 0),
		("1", "1", 10, true, "corrupted", true, 1),
		("1", nil, 10, false, "1", false, 1),
		(md5, nil, 10, true, md5.lowercased(), false, 1),
	]
	for (hash, previousHash, destinationSize, verify, actual, expected, expectedCalls) in cases {
		let item = manifestFile(hash: hash)
		var checksumCalls = 0
		let result = GameInstaller.needsDownload(
			item,
			destinationSize: destinationSize,
			previousFile: previousHash.map { manifestFile(hash: $0) },
			verifyAllExistingFiles: verify,
			checksum: {
				checksumCalls += 1
				return actual
			}
		)
		#expect(result == expected, "\(hash) \(previousHash ?? "-") \(actual)")
		#expect(checksumCalls == expectedCalls)
	}
}

@Test
func manifestValidationRejectsPerFileAndAggregateLimits() throws {
	let installer = GameInstaller(
		api: InstallerAPI(
			manifest: GameManifest(source: "payload", file: []),
			cdn: CDNConfiguration(
				primaryCdn: URL(string: "https://example.invalid")!,
				backUpCdn: URL(string: "https://example.invalid")!)),
		compatibilityManager: GameCompatibilityManager())
	for size in ["-1", "+1", "01", " 1", "1.0", "9223372036854775808"] {
		#expect(throws: DecodingError.self) {
			_ = try JSONDecoder().decode(
				ManifestFile.self, from: manifestJSON(hash: "0", size: size))
		}
	}
	let file = try decodeManifestFile(path: "large", size: "1099511627777")
	#expect(throws: LauncherError.self) {
		try installer.validateManifestPaths(GameManifest(source: "payload", file: [file]))
	}
	let maximum = try decodeManifestFile(path: "file", size: "1099511627776")
	let aggregate = GameManifest(
		source: "payload",
		file: (0..<5).map {
			ManifestFile(path: "\(maximum.path)-\($0)", hash: maximum.hash, size: maximum.size)
		})
	#expect(throws: LauncherError.self) { try installer.validateManifestPaths(aggregate) }
}

private func decodeManifestFile(path: String, size: String) throws -> ManifestFile {
	try JSONDecoder().decode(
		ManifestFile.self, from: manifestJSON(path: path, hash: "0", size: size))
}

private func manifestJSON(path: String = "bin/game.dat", hash: String, size: String) -> Data {
	Data(#"{"path":"\#(path)","hash":"\#(hash)","size":"\#(size)"}"#.utf8)
}
