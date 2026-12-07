// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation
import Testing

@testable import ArknightsGameRuntime

private func manifestData(
	architecture: String?,
	macDriver: String = "lib/wine/aarch64-unix/winemac.so",
	mesa: Bool = false
) throws -> Data {
	var root: [String: Any] = [
		"prefixRevision": 2,
		"runtime": [
			"name": "Test Runtime",
			"version": "1.0.0",
			"sha256": String(repeating: "a", count: 64),
			"sizeBytes": 4,
		],
		"interface": [
			// Manifests installed before archive schema 3 still carry this key; decoding ignores it.
			"archive": ["wineDirectory": "Wine", "dxmtDirectory": "DXMT"],
			"executables": ["bin/wine64", "bin/wineserver"],
			"features": [
				"hardwareCursor": true,
				"metalFXSpatialUpscaling": false,
				"nativeFullscreenSpace": false,
			],
			"requiredFiles": ["lib/wine/aarch64-unix/winemac.so"],
			"macDriver": macDriver,
			"launcher": ["path": "bin/Arknights", "target": "wine64"],
			"dxmt": [
				"payloadDirectory": "DXMT",
				"destinations": ["x64": "system32"],
				"libraries": ["d3d11.dll"],
			],
		],
	]
	if let architecture {
		root["architecture"] = architecture
	}
	if mesa {
		root["components"] = ["wine": "11.22", "mesa": "27.0.0-devel-aef7195d"]
		root["provenance"] = ["mesaCommit": "aef7195d4f0eb45087c1d3c2baa596595efe6d96"]
	}
	return try JSONSerialization.data(withJSONObject: root)
}

struct RuntimeManifestTests {
	@Test
	func decodesTheExplicitArchitecture() throws {
		let data = try manifestData(architecture: "arm")
		let manifest = try JSONDecoder().decode(RuntimeManifest.self, from: data)

		#expect(manifest.architecture == .arm)
		#expect(manifest.revision == "\(String(repeating: "a", count: 64))-prefix-2")
		#expect(manifest.interface.dxmt.payloadDirectory == "DXMT")
		#expect(manifest.interface.dxmtPayloadFiles == ["DXMT/x64/d3d11.dll"])
	}

	@Test(arguments: [true, false])
	func decodesTheMesaPinOnlyWhenTheManifestCarriesIt(hasMesa: Bool) throws {
		let data = try manifestData(architecture: "arm", mesa: hasMesa)
		let manifest = try JSONDecoder().decode(RuntimeManifest.self, from: data)

		#expect(manifest.components?.mesa == (hasMesa ? "27.0.0-devel-aef7195d" : nil))
		#expect(
			manifest.provenance?.mesaCommit
				== (hasMesa ? "aef7195d4f0eb45087c1d3c2baa596595efe6d96" : nil))
	}

	@Test
	func doesNotInferTheLaneFromTheDriverOrRuntimeName() {
		#expect(throws: DecodingError.self) {
			let data = try manifestData(architecture: nil)
			_ = try JSONDecoder().decode(RuntimeManifest.self, from: data)
		}
	}

	@Test
	func aStaleDriverCannotOverrideTheDeclaredLane() throws {
		let data = try manifestData(
			architecture: "x86", macDriver: "lib/wine/aarch64-unix/winemac.so")
		let manifest = try JSONDecoder().decode(RuntimeManifest.self, from: data)

		#expect(manifest.architecture == .x86)
	}
}
