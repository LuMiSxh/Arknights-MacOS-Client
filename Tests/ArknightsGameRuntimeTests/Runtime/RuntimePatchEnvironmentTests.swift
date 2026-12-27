// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation
import Testing

@testable import ArknightsGameRuntime

private let sharedGateKeys = [
	"LMISXH_AKMOCL_ACE_IMPORTS",
	"LMISXH_AKMOCL_APPCONTAINER",
	"LMISXH_AKMOCL_WINSOCK",
	"LMISXH_AKMOCL_CEF",
	"LMISXH_AKMOCL_CN",
	"LMISXH_AKMOCL_FULLSCREEN",
	"LMISXH_AKMOCL_CURSOR",
	"LMISXH_AKMOCL_MENU",
	"LMISXH_AKMOCL_SQUIRCLE_ICON",
]
private let x86GateKeys = [
	"LMISXH_AKMOCL_AUDIO",
	"LMISXH_AKMOCL_ACE_TIMING",
	"LMISXH_AKMOCL_ACE_DISPATCHER",
	"LMISXH_AKMOCL_ACE_ROSETTA",
]
private let armGateKeys = [
	"LMISXH_AKMOCL_EFLAGS",
	"LMISXH_AKMOCL_HYBRID_THREAD",
	"LMISXH_AKMOCL_LOADER_LINK",
]

private func gateKeys(for lane: RuntimeLane) -> [String] {
	sharedGateKeys + (lane == .arm ? armGateKeys : x86GateKeys)
}

struct PatchLaunchState: Sendable, CustomTestStringConvertible {
	let region: GameRegion
	let lane: RuntimeLane
	let usesHardwareCursor: Bool
	let displayMode: GameDisplayMode
	let expectedHardwareCursor: String
	let expectedFullscreen: String

	var testDescription: String {
		"\(region.rawValue)-\(lane.rawValue)-\(expectedHardwareCursor)-\(expectedFullscreen)"
	}
}

private let patchFeatureStates: [(Bool, GameDisplayMode, String, String)] = [
	(true, .fullscreen, "1", "1"),
	(false, .windowed, "0", "0"),
]

private let patchLaunchStates: [PatchLaunchState] =
	GameRegion.allCases.flatMap { region in
		RuntimeLane.allCases.flatMap { lane in
			patchFeatureStates.map { state in
				PatchLaunchState(
					region: region,
					lane: lane,
					usesHardwareCursor: state.0,
					displayMode: state.1,
					expectedHardwareCursor: state.2,
					expectedFullscreen: state.3
				)
			}
		}
	}

@Test(arguments: patchLaunchStates)
func runtimePatchEnvironmentSendsEveryGateOfTheLaneWithAnExplicitValue(
	_ state: PatchLaunchState
) {
	let environment = RuntimePatchEnvironment.environment(
		for: state.region,
		lane: state.lane,
		usesHardwareCursor: state.usesHardwareCursor,
		displayMode: state.displayMode
	)

	#expect(Set(environment.keys) == Set(gateKeys(for: state.lane)))
	for key in gateKeys(for: state.lane) {
		#expect(environment[key] == "0" || environment[key] == "1")
	}

	let chinaCompatibility =
		state.region == .china || state.region == .chinaBilibili ? "1" : "0"
	#expect(environment["LMISXH_AKMOCL_CEF"] == chinaCompatibility)
	#expect(environment["LMISXH_AKMOCL_CN"] == chinaCompatibility)
	#expect(
		environment["LMISXH_AKMOCL_CURSOR"] == state.expectedHardwareCursor)
	#expect(
		environment["LMISXH_AKMOCL_FULLSCREEN"] == state.expectedFullscreen)

	let optOutKeys = gateKeys(for: state.lane).filter {
		![
			"LMISXH_AKMOCL_CEF", "LMISXH_AKMOCL_CN", "LMISXH_AKMOCL_FULLSCREEN",
			"LMISXH_AKMOCL_CURSOR",
		].contains($0)
	}
	for key in optOutKeys {
		#expect(environment[key] == "1")
	}
}
