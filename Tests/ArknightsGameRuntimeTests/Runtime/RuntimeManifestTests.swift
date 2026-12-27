// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation
import Testing

@testable import ArknightsGameRuntime

/// The complete x86 `RUNTIME.json` that launcher 1.0.x wrote for runtime 1.0.8.
private let launcher10Record = #"""
	{
	  "architecture" : "x86",
	  "components" : {
	    "dxmt" : "0.80-438-g0060b56",
	    "moltenvk" : "1.4.2",
	    "wine" : "11.17"
	  },
	  "interface" : {
	    "dxmt" : {
	      "destinations" : {
	        "x64" : "system32"
	      },
	      "libraries" : [
	        "d3d10core.dll",
	        "d3d11.dll",
	        "dxgi.dll",
	        "winemetal.dll"
	      ],
	      "payloadDirectory" : "DXMT"
	    },
	    "executables" : [
	      "bin\/wine64",
	      "bin\/wineserver"
	    ],
	    "features" : {
	      "hardwareCursor" : true,
	      "metalFXSpatialUpscaling" : true,
	      "nativeFullscreenSpace" : true
	    },
	    "launcher" : {
	      "path" : "bin\/Arknights",
	      "target" : "wine64"
	    },
	    "macDriver" : "lib\/wine\/x86_64-unix\/winemac.so",
	    "requiredFiles" : [
	      "lib\/wine\/x86_64-unix\/winecoreaudio.so",
	      "lib\/wine\/x86_64-unix\/winemac.so",
	      "lib\/wine\/x86_64-windows\/winemetal.dll"
	    ]
	  },
	  "prefixRevision" : 2,
	  "provenance" : {
	    "dxmtCommit" : "0060b56d03e841f345dd6c261342b43a8cf8ad4a",
	    "wineCommit" : "a54b8240683e92bf4c15cb1ba6bf92a9539bd768"
	  },
	  "runtime" : {
	    "name" : "Arknights macOS Runtime 1.0.8",
	    "sha256" : "da05dc765976ac7cdd793c736a7e106a48cc12258bb0d2908d50bb6d5ef2712c",
	    "sizeBytes" : 58149888,
	    "version" : "1.0.8"
	  }
	}
	"""#

struct RuntimeManifestTests {
	/// The prefix stores the revision, so it must not change for an installed archive.
	@Test
	func readsA10xInstallAndKeepsItsPrefixRevision() throws {
		let manifest = try JSONDecoder().decode(
			RuntimeManifest.self, from: Data(launcher10Record.utf8))

		#expect(manifest.architecture == .x86)
		#expect(manifest.runtime.version == "1.0.8")
		#expect(
			manifest.revision
				== "da05dc765976ac7cdd793c736a7e106a48cc12258bb0d2908d50bb6d5ef2712c-prefix-2")
	}
}
