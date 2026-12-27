// SPDX-License-Identifier: MPL-2.0

import ArknightsCore

/// The archive paths that the launcher relies on under runtime contract 5, relative to the
/// runtime root.
struct RuntimeLayout: Sendable {
	static let launcher = "bin/Arknights"
	static let launcherTarget = "wine64"
	static let wineserver = "bin/wineserver"
	static let executables = ["bin/wine64", wineserver]
	static let dxmtDirectory = "DXMT/x64"
	static let wineInf = "share/wine/wine.inf"

	let lane: RuntimeLane

	/// The builtin PE libraries that Wine copies into `system32`.
	var nativeLibraries: String {
		switch lane {
		case .x86: "lib/wine/x86_64-windows"
		case .arm: "lib/wine/aarch64-windows"
		}
	}

	/// The builtin 32-bit PE libraries that fill `syswow64`, which only the ARM lane ships.
	var i386Libraries: String? {
		switch lane {
		case .x86: nil
		case .arm: "lib/wine/i386-windows"
		}
	}

	/// The DXMT libraries that the prefix setup copies into `system32`.
	var dxmtLibraries: [String] {
		let shared = ["d3d10core.dll", "d3d11.dll", "dxgi.dll"]
		return switch lane {
		case .x86: shared + ["winemetal.dll"]
		case .arm: shared
		}
	}

	/// The externally signed loader bundle, which only the ARM lane ships.
	var loaderBundle: String? {
		switch lane {
		case .x86: nil
		case .arm: "lib/wine/aarch64-unix/Arknights.app"
		}
	}
}
