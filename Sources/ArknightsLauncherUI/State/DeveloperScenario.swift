// SPDX-License-Identifier: MPL-2.0

#if DEBUG
	/// A launcher state for `just preview --state=NAME`. Each case sets only fields that
	/// `DeveloperSimulationState` already simulates.
	nonisolated enum DeveloperScenario: String, CaseIterable {
		case ready
		case install
		case preparing
		case downloading
		case stalled
		case verifying
		case paused
		case gameUpdate = "game-update"
		case launching
		case running
		case failure
		case runtimeMissing = "runtime-missing"
		case rosettaMissing = "rosetta-missing"
		case setup
		case announcement
		case launcherUpdate = "launcher-update"

		@MainActor var simulation: DeveloperSimulationState {
			var state = DeveloperSimulationState()
			switch self {
			case .ready:
				break
			case .install:
				state.installedRegions = []
			case .preparing:
				state.lifecycle = .installing
				state.phase = .preparing
				state.progress = .unknown
				state.installedRegions = []
			case .downloading:
				state.lifecycle = .installing
				state.phase = .downloading
				state.installedRegions = []
			case .stalled:
				state.lifecycle = .installing
				state.phase = .downloading
				state.transfer = .stalled
				state.installedRegions = []
			case .verifying:
				state.lifecycle = .installing
				state.phase = .verifying
			case .paused:
				state.lifecycle = .paused
				state.progress = .early
				state.installedRegions = []
			case .gameUpdate:
				state.updateAvailable = true
			case .launching:
				state.lifecycle = .launching
			case .running:
				state.lifecycle = .running
			case .failure:
				state.failure = .runtime
			case .runtimeMissing:
				state.runtime = .notInstalled
			case .rosettaMissing:
				state.rosettaMissing = true
			case .setup:
				state.onboardingRequired = true
			case .announcement:
				state.announcement = true
			case .launcherUpdate:
				state.launcherUpdate = .available
			}
			return state
		}
	}
#endif
