// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameRuntime
import Foundation

/// One lane of a contract 5 runtime configuration.
package func makeRuntimeLane(
	url: String = "https://example.test/runtime.tar.xz",
	sha256: String = String(repeating: "a", count: 64),
	sizeBytes: Int = 4,
	minimumMacOS: String = "15.0",
	deltas: [[String: Any]] = []
) -> [String: Any] {
	let component: [String: Any] = [
		"version": "11.17", "repository": "https://example.test/wine",
		"commit": "e0aa380780b73e20fabcfe78fd42713b94929a53",
	]
	return [
		"minimumMacOS": minimumMacOS,
		"archive": ["url": url, "sha256": sha256, "sizeBytes": sizeBytes],
		"deltas": deltas,
		"components": ["wine": component, "dxmt": component],
	]
}

/// A decoded contract 5 runtime configuration with both lanes.
package func makeRuntimeConfiguration(
	version: String = "1.0.0",
	x86: [String: Any] = makeRuntimeLane(),
	arm: [String: Any] = makeRuntimeLane(minimumMacOS: "26.0")
) throws -> RuntimeConfiguration {
	let root: [String: Any] = [
		"schemaVersion": 5,
		"version": version,
		"lanes": ["x86_64": x86, "arm64": arm],
	]
	return try JSONDecoder().decode(
		RuntimeConfiguration.self, from: JSONSerialization.data(withJSONObject: root))
}

/// Writes the minimal installed-runtime marker for a version and lane.
package func makeInstalledRuntime(
	version: String,
	lane: RuntimeLane,
	paths: AppPaths
) throws {
	let directory = paths.runtimeVersionDirectory(for: lane, version: version)
	try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
	try Data(#"{"architecture":"\#(lane.rawValue)"}"#.utf8).write(
		to: directory.appending(path: "RUNTIME.json"))
	let selectionFile = paths.runtimeSelectionFile
	if !FileManager.default.fileExists(atPath: selectionFile.path) {
		try RuntimeSelectionStore(fileURL: selectionFile).save(
			RuntimeSelection(override: paths.runtimeLane))
	}
	try RuntimeStore(
		paths: paths, selectionStore: RuntimeSelectionStore(fileURL: selectionFile)
	).recordInstalled(lane: lane, version: version)
}
