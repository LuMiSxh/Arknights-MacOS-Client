// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsTestSupport
import CryptoKit
import Foundation

@testable import ArknightsGameRuntime

func sha256Hex(_ data: Data) -> String {
	SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

func makePin(
	archive: Data,
	lane: RuntimeLane = .x86,
	sha256: String? = nil,
	version: String = "1.0.0",
	deltas: [PinnedRuntimeDelta] = []
) -> PinnedRuntime {
	PinnedRuntime(
		lane: lane,
		version: version,
		url: URL(string: "https://download.test/runtime.tar.xz")!,
		sha256: sha256 ?? sha256Hex(archive),
		sizeBytes: archive.count,
		minimumMacOS: OperatingSystemVersion(majorVersion: 15, minorVersion: 0, patchVersion: 0),
		components: RuntimeComponents(
			wine: .init(version: "11.17", commit: "e0aa380"),
			dxmt: .init(version: "0.80", commit: "0060b56")),
		deltas: deltas
	)
}

func makeInstallerPaths(_ temporary: TemporaryDirectory) -> AppPaths {
	AppPaths(
		applicationSupportDirectory: temporary.url,
		runtimeSelection: RuntimeSelection(override: .x86)
	)
}

func makeInstaller(
	paths: AppPaths,
	route: StubURLProtocol.Route,
	macOSVersion: OperatingSystemVersion = OperatingSystemVersion(
		majorVersion: 26, minorVersion: 0, patchVersion: 0),
	clock: any Clock<Duration> = ContinuousClock()
) -> RuntimeInstaller {
	RuntimeInstaller(
		paths: paths,
		selectionStore: RuntimeSelectionStore(fileURL: paths.runtimeSelectionFile),
		access: RuntimeAccess(macOSVersion: macOSVersion),
		session: route.session,
		clock: clock
	)
}
