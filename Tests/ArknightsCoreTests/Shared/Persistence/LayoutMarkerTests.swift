// SPDX-License-Identifier: MPL-2.0

import ArknightsTestSupport
import Foundation
import Testing

@testable import ArknightsCore

private func makePaths(in temporary: TemporaryDirectory) -> AppPaths {
	AppPaths(
		applicationSupportDirectory: temporary.url.appending(
			path: "Support", directoryHint: .isDirectory),
		cachesDirectory: temporary.url.appending(path: "Caches", directoryHint: .isDirectory),
		libraryDirectory: temporary.url.appending(path: "Library", directoryHint: .isDirectory),
		runtimeSelection: RuntimeSelection(override: .x86)
	)
}

@Test
func aFreshDataFolderGetsTheArtworkDirectoryAndTheCurrentSchemaMarker() throws {
	let temporary = try TemporaryDirectory("LayoutMarkerTests")
	defer { temporary.remove() }
	let paths = makePaths(in: temporary)

	try LayoutMarker.ensure(paths: paths)

	let document = try JSONSerialization.jsonObject(with: Data(contentsOf: paths.layoutFile))
	#expect((document as? [String: Int]) == ["schemaVersion": 1])
	var isDirectory: ObjCBool = false
	#expect(
		FileManager.default.fileExists(
			atPath: paths.artworkDirectory.path, isDirectory: &isDirectory)
			&& isDirectory.boolValue)
}

@Test
func aMarkerWrittenBy1_0KeepsItsContentAndRestoresAMissingArtworkDirectory() throws {
	let temporary = try TemporaryDirectory("LayoutMarkerTests")
	defer { temporary.remove() }
	let paths = makePaths(in: temporary)
	let marker = Data(#"{"schemaVersion":1,"leftoversCleaned":true}"#.utf8)
	try FileManager.default.createDirectory(
		at: paths.applicationSupportRoot, withIntermediateDirectories: true)
	try marker.write(to: paths.layoutFile)

	try LayoutMarker.ensure(paths: paths)

	#expect(try Data(contentsOf: paths.layoutFile) == marker)
	#expect(FileManager.default.fileExists(atPath: paths.artworkDirectory.path))
}

@Test
func aFutureSchemaVersionIsRejectedAndLeftUntouched() throws {
	let temporary = try TemporaryDirectory("LayoutMarkerTests")
	defer { temporary.remove() }
	let paths = makePaths(in: temporary)
	let marker = Data(#"{"schemaVersion":2}"#.utf8)
	try FileManager.default.createDirectory(
		at: paths.applicationSupportRoot, withIntermediateDirectories: true)
	try marker.write(to: paths.layoutFile)

	#expect(throws: LayoutMarkerError.unsupportedSchema(paths.layoutFile, 2)) {
		try LayoutMarker.ensure(paths: paths)
	}
	#expect(try Data(contentsOf: paths.layoutFile) == marker)
}

@Test
func aSymbolicLinkInPlaceOfTheArtworkDirectoryIsRejectedAndNotFollowed() throws {
	let temporary = try TemporaryDirectory("LayoutMarkerTests")
	defer { temporary.remove() }
	let paths = makePaths(in: temporary)
	let target = temporary.url.appending(path: "Elsewhere", directoryHint: .isDirectory)
	try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
	try FileManager.default.createDirectory(
		at: paths.applicationSupportRoot, withIntermediateDirectories: true)
	try FileManager.default.createSymbolicLink(
		at: paths.artworkDirectory, withDestinationURL: target)

	#expect(throws: LayoutMarkerError.unsafeNode(paths.artworkDirectory)) {
		try LayoutMarker.ensure(paths: paths)
	}
}
