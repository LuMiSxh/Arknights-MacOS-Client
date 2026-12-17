// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem

#if DEBUG
	import Foundation

	// Developer-preview actions. They change only `DeveloperSimulationState`, so a preview
	// never starts a download, refresh, game process, or system change.
	@MainActor
	struct SimulatedLauncherActions: LauncherActions {
		unowned let model: LauncherViewModel

		private var simulation: DeveloperSimulationState? { model.developerSimulation }

		var canRequestDockLaunch: Bool {
			model.canRequestDockLaunch
		}

		/// A preview never writes to disk.
		var isSavingDiagnostics: Bool { false }

		func saveDiagnostics() async {}

		func selectRegion(_ newRegion: GameRegion) {
			model.updateDeveloperSimulation { simulation in
				simulation.selectedRegion = newRegion
			}
		}

		func installOrUpdate() { repairGame() }

		func repairGame() {
			model.updateDeveloperSimulation {
				$0.failure = .none
				$0.lifecycle = .installing
				$0.hasPartialDownload = false
				$0.updateAvailable = true
			}
		}

		func verifyGameFiles() {}

		func cancelDownload() {
			model.updateDeveloperSimulation {
				$0.failure = .none
				$0.lifecycle = .paused
				$0.hasPartialDownload = true
			}
		}

		func checkGameUpdates() {
			guard !model.isMigratingStorage else { return }
			model.updateDeveloperSimulation {
				$0.failure = .none
				$0.lifecycle = .ready
				$0.updateAvailable = true
			}
		}

		func checkLauncherUpdates() {
			guard !model.isMigratingStorage else { return }
			model.updateDeveloperSimulation {
				$0.failure = .none
				$0.launcherUpdate = .available
			}
		}

		func checkAnnouncements() {
			guard !model.isMigratingStorage else { return }
			model.updateDeveloperSimulation { $0.announcement = true }
		}

		func launcherUpdateCheckForOnboarding() async -> LauncherUpdateCheckOutcome {
			switch simulation?.launcherUpdate {
			case .current, .none: .current
			case .available: .updateAvailable(DeveloperSimulationState.launcherUpdateVersion)
			case .failed: .failed
			}
		}

		// Shows the real update dialog with a fixture instead of starting Sparkle.
		func openLauncherUpdate() {
			let driver = model.communication.launcherUpdateUserDriver
			let dismiss: () -> Void = { [weak driver] in driver?.dismissUpdateInstallation() }
			switch simulation?.launcherUpdate {
			case .failed:
				driver.showUpdaterError(
					NSError(domain: "Developer", code: 1), acknowledgement: dismiss)
			case .available:
				driver.dismissUpdateInstallation()
				driver.version = DeveloperSimulationState.launcherUpdateVersion
				driver.phase = .available
				driver.pendingReply = .choice { [weak driver] choice in
					guard choice == .install else { return }
					driver?.showReady { _ in dismiss() }
				}
			case .current, .none:
				driver.showUpdateNotFoundWithError(
					NSError(domain: "Developer", code: 1), acknowledgement: dismiss)
				driver.message = nil
			}
		}

		func refreshIntelTranslationForUI(force: Bool) async -> IntelTranslationState {
			if let simulation {
				model.applyDeveloperTranslationCheck(simulation)
			}
			return model.intelTranslation.state
		}

		func launch() {
			guard model.arknights.gameSession.canLaunch,
				model.lifecycle.state.presentation.failure?.blocksGameLaunch != true
			else { return }
			model.updateDeveloperSimulation {
				$0.failure = .none
				$0.lifecycle = .launching
			}
		}

		// A simulation never presents the ACE warning, so there is nothing to confirm.
		func confirmACEWarningAndLaunch() {}

		func cancelACEWarning() {}

		func stopGame() {
			model.updateDeveloperSimulation {
				$0.failure = .none
				$0.lifecycle = .ready
			}
		}

		func stopGameForApplicationTermination() {}

		func launchFromDock(region: GameRegion) async -> Bool {
			guard var simulation,
				canRequestDockLaunch,
				model.intelTranslation.allowsWine,
				simulation.installedRegions.contains(region),
				simulation.isInstalled,
				!simulation.hasPartialDownload,
				!simulation.updateAvailable,
				model.lifecycle.state.presentation.failure?.blocksGameLaunch != true
			else { return false }
			simulation.selectedRegion = region
			simulation.failure = .none
			simulation.lifecycle = .running
			model.applyDeveloperSimulation(simulation)
			return true
		}

		func chooseInstallDirectory() {}

		func locateExistingInstallation() {}

		func resetAllLauncherSettings() {
			guard model.lifecycle.activity == .idle,
				model.settings.resetToDefaults(
					canModifyLaunchOptions: !model.arknights.gameSession.isGameActive)
			else {
				return
			}
			model.log.info(.settings, "reset")
		}

		func uninstallGame() {}

		func resetArtwork() {}

		func installRuntime(_ lane: RuntimeLane) async -> Bool {
			if lane != model.runtimeSelection.selectedLane {
				model.runtimeSelection.simulateSelect(override: lane)
			}
			model.updateDeveloperSimulation { $0.runtime = .installed }
			return true
		}

		func pauseRuntimeDownload() {
			model.runtimeSelection.simulatePause()
		}

		func selectRuntimeOverride(_ lane: RuntimeLane?) -> Bool {
			model.runtimeSelection.simulateSelect(override: lane)
			return true
		}

		func removeOtherRuntime() async -> Bool { true }

		func removeSelectedRuntime() async -> Bool { true }

		func installRosetta() async -> IntelTranslationState {
			guard simulation?.rosettaMissing == true else {
				return await refreshIntelTranslationForUI(force: false)
			}
			model.lifecycle.state.readiness.rosettaInstallation = .installing
			await Task.yield()
			model.lifecycle.state.readiness.rosettaInstallation = .idle
			model.lifecycle.state.readiness.intelTranslation = .available
			model.updateDeveloperSimulation { $0.rosettaMissing = false }
			return .available
		}

		@discardableResult
		func performRecoveryAction(
			_ action: RecoveryAction,
			failureID: UUID
		) -> RecoveryActionDisposition {
			guard action == .retry else {
				return model.performRecoveryAction(action, failureID: failureID)
			}
			guard let failure = model.lifecycle.state.presentation.failure, failure.id == failureID,
				failure.actions.contains(action)
			else { return .ignored }
			if failure.context.operation == .intelTranslationPreflight,
				model.lifecycle.activity != .idle
			{
				return .ignored
			}
			guard model.lifecycle.consumeFailure(id: failureID) != nil else { return .ignored }
			model.log.info(
				.app, "recovery-selected", ["action": action.rawValue, "result": "simulated"])
			model.updateDeveloperSimulation {
				$0.failure = .none
				switch failure.context.operation {
				case .configurationRefresh, .intelTranslationPreflight:
					$0.lifecycle = .ready
				case .install, .update, .repair:
					$0.lifecycle = .installing
				default:
					$0.lifecycle = .launching
				}
			}
			return .completed
		}

		func confirmRepair(failureID: UUID) {
			guard let failure = model.lifecycle.state.presentation.failure, failure.id == failureID,
				failure.actions.contains(.repair),
				failure.context.region == model.arknights.installation.region.supportRegion,
				model.arknights.installation.isInstalled, model.arknights.installation.canInstall,
				model.lifecycle.consumeFailure(id: failureID) != nil
			else { return }
			model.log.info(
				.app, "recovery-selected",
				["action": RecoveryAction.repair.rawValue, "result": "simulated"])
			model.updateDeveloperSimulation {
				$0.failure = .none
				$0.lifecycle = .installing
				$0.hasPartialDownload = false
				$0.updateAvailable = true
			}
		}
	}
#endif
