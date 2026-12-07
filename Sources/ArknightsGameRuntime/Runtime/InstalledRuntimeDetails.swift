// SPDX-License-Identifier: MPL-2.0

/// Versions and source commits that the bundled `RUNTIME.json` pins. A field is nil when the file omits it.
struct RuntimePins: Equatable, Sendable {
	var wineVersion: String?
	var wineCommit: String?
	var dxmtVersion: String?
	var dxmtCommit: String?
	var mesaVersion: String?
	var mesaCommit: String?
}

/// What the installed runtime reports about itself. Settings → About shows it.
package struct InstalledRuntimeDetails: Equatable, Sendable {
	package let name: String
	package let architecture: String
	package let wineVersion: String?
	package let wineCommit: String?
	package let dxmtVersion: String?
	package let dxmtCommit: String?
	package let mesaVersion: String?
	package let mesaCommit: String?
	package let hardwareCursor: Bool
	package let metalFXSpatialUpscaling: Bool
	package let nativeFullscreenSpace: Bool

	init(
		name: String,
		pins: RuntimePins,
		features: RuntimeFeatures,
		architecture: String = "Unknown"
	) {
		self.name = name
		self.architecture = architecture
		wineVersion = pins.wineVersion
		wineCommit = pins.wineCommit
		dxmtVersion = pins.dxmtVersion
		dxmtCommit = pins.dxmtCommit
		mesaVersion = pins.mesaVersion
		mesaCommit = pins.mesaCommit
		hardwareCursor = features.hardwareCursor
		metalFXSpatialUpscaling = features.metalFXSpatialUpscaling
		nativeFullscreenSpace = features.nativeFullscreenSpace
	}
}
