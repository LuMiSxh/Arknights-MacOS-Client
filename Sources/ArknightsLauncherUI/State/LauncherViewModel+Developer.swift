// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsCustomization
import ArknightsGameRuntime

#if DEBUG
	import AppKit
	import Foundation

	extension LauncherViewModel {
		func applyDeveloperSimulation(_ simulation: DeveloperSimulationState) {
			let simulation = simulation.normalized()
			developerSimulation = simulation

			if arknights.installation.region != simulation.selectedRegion {
				lifecycle.simulateActivity(.idle)
				_ = arknights.installation.selectRegion(simulation.selectedRegion)
			}
			for region in GameRegion.allCases {
				arknights.installation.setRegionInstalled(
					region, simulation.installedRegions.contains(region))
			}

			communication.resetPopupQueueForDeveloper()
			arknights.installation.cancelInstalledStateRefresh()
			arknights.installation.isAwaitingInstalledState = false
			arknights.installation.configuration = Self.developerConfiguration
			arknights.installation.progress = simulation.downloadProgress
			if let version = simulation.installedVersion {
				arknights.installation.installPresence = .installed(version: version)
			} else if simulation.hasPartialDownload {
				arknights.installation.installPresence = .partialDownload
			} else {
				arknights.installation.installPresence = .absent
			}
			arknights.installation.isGameUpdateAvailable = simulation.updateAvailable
			runtimeSelection.simulate(simulatedRuntime(for: simulation.runtime))
			arknights.gameSession.runtimeVersion = RuntimeSelectionController.simulatedVersion
			communication.launcherUpdateVersion = simulation.launcherUpdateVersion
			communication.isCheckingLauncherUpdates = false
			lifecycle.state.refresh = .idle
			lifecycle.simulateActivity(simulatedActivity(for: simulation))
			lifecycle.setStatus(simulation.status, clearsFailure: simulation.failure == .none)
			settings.arknights.showsServerResetCountdown = simulation.showStatusPill
			settings.showsGameVersion = simulation.showVersionPill
			settings.showsPlayingMusic = simulation.showMusicPill
			settings.usesDynamicTheme = simulation.usesDynamicTheme
			developerAccessibilityMusicTitle =
				simulation.longAccessibilityText
				? "A very long Arknights soundtrack title for keyboard and layout checks"
				: "Developer preview soundtrack"
			applyDeveloperFailure(simulation)
			applyDeveloperTranslationCheck(simulation)
			if simulation.announcement { enqueueDeveloperAnnouncement() }
		}

		/// Applies the preview's scenario and keeps its window requests for the first window.
		package func startDeveloperPreview(_ options: DeveloperPreviewOptions) {
			guard developerSimulation != nil else { return }
			if let scenario = options.scenario {
				applyDeveloperSimulation(scenario.simulation)
			}
			pendingDeveloperPreviewRequest = options
		}

		/// Hands the window requests out once, when the first window appears.
		func takeDeveloperPreviewRequest() -> DeveloperPreviewOptions? {
			defer { pendingDeveloperPreviewRequest = nil }
			return pendingDeveloperPreviewRequest
		}

		func applyDeveloperTranslationCheck(_ simulation: DeveloperSimulationState) {
			intelTranslation.applyAvailabilityCheck(
				IntelTranslationCheck(
					state: simulation.rosettaMissing ? .rosettaMissing : .available,
					diagnostics: "Developer preview"
				)
			)
		}

		func updateDeveloperSimulation(_ update: (inout DeveloperSimulationState) -> Void) {
			guard var simulation = developerSimulation else { return }
			update(&simulation)
			applyDeveloperSimulation(simulation)
		}

		func loadDeveloperArtwork() async {
			let region = arknights.installation.region
			if await customization.loadCustomArtwork() { return }
			let artworkCache = customization.artworkCache
			do {
				let currentBranding = try await api.branding(region: region)
				guard isDeveloperMode, arknights.installation.region == region else { return }
				refreshController.branding = currentBranding
				do {
					let logoData = try await artworkCache.officialLogoData(for: region)
					var logo: CGImage?
					if let logoData { logo = await CustomizationImageIO.decodeImage(logoData) }
					guard arknights.installation.region == region else { return }
					customization.officialLogo = logo.map { NSImage(cgImage: $0, size: .zero) }
				} catch {
					log.warning(.customization, "developer-logo-load-failed", error: error)
				}
				do {
					if let imageData = try await artworkCache.imageData(
						for: currentBranding,
						region: region
					), let decoded = await CustomizationImageIO.decodeImage(imageData),
						let artworkCacheKey = artworkCache.cacheKey(for: currentBranding)
					{
						guard arknights.installation.region == region else { return }
						customization.setHeroArtwork(
							NSImage(cgImage: decoded, size: .zero),
							themeCacheKey: CustomizationController.officialThemeCacheKey(
								for: region,
								artworkCacheKey: artworkCacheKey
							)
						)
					}
				} catch {
					log.warning(.customization, "developer-artwork-load-failed", error: error)
				}
			} catch {
				log.warning(.customization, "developer-branding-load-failed", error: error)
			}
		}

		private func applyDeveloperFailure(_ simulation: DeveloperSimulationState) {
			let region = simulation.selectedRegion
			guard let operation = simulation.failure.operation else {
				if lifecycle.state.presentation.failure?.context.operation
					!= .intelTranslationPreflight
					|| !arknights.installation.isInstalled
				{
					lifecycle.clearFailure()
				}
				return
			}
			let code = simulation.failureCode
			let isConfiguration = operation == .configurationRefresh
			let existingFailure = lifecycle.state.presentation.failure
			let isSameFailure =
				existingFailure?.code == code && existingFailure?.context.operation == operation
				&& existingFailure?.context.region == region.supportRegion
			let error: any LauncherDiagnosticError =
				isConfiguration
				? LauncherError.invalidResponse
				: GameRuntimeError.runtimeExited(
					status: 1, log: arknights.gameSession.paths.runtimeLogFile(for: region))
			lifecycle.state.presentation.failure = LauncherFailurePresentation(
				id: isSameFailure ? existingFailure?.id ?? UUID() : UUID(),
				message: launcherUserMessage(for: error),
				code: code,
				context: SupportContext(operation: operation, region: region.supportRegion),
				actions: isConfiguration
					? [.retry, .openTroubleshooting, .reportProblem]
					: LauncherLifecycleStore.recoveryActions(
						for: code,
						canRepair: simulation.isInstalled && operation != .runtimeStop),
				blocksGameLaunch: isConfiguration && !simulation.isInstalled
			)
		}

		private func enqueueDeveloperAnnouncement() {
			communication.enqueuePopup(
				LauncherPopup(
					id: "developer-announcement",
					title: "Help improve Arknights Client",
					content: .markdown(
						"Found a bug or have an idea? Share it on GitHub so it can be tracked."
					),
					dismissTitle: "Done",
					actionTitle: "Open GitHub Issues",
					actionURL: URL(
						string: "https://github.com/LuMiSxh/Arknights-MacOS-Client/issues")
				)
			)
		}

		private func simulatedActivity(for simulation: DeveloperSimulationState) -> LauncherActivity
		{
			switch simulation.lifecycle {
			case .ready, .paused: .idle
			case .installing:
				.installing(id: UUID(), stage: simulation.installationStage)
			case .launching:
				.launchingGame(sessionID: UUID(), processIdentifier: nil)
			case .running:
				.runningGame(sessionID: UUID(), processIdentifier: 4242)
			}
		}

		private func simulatedRuntime(
			for runtime: DeveloperSimulationState.Runtime
		) -> RuntimeSelectionController.SimulatedState? {
			switch runtime {
			case .real: nil
			case .notInstalled: .notInstalled
			case .installed: .installed
			case .installing: .installing
			case .failed: .failed
			}
		}

		private static let developerConfiguration = GameConfiguration(
			gameLatestVersion: "042.0.0",
			gameLatestFilePath: "client.zip",
			gameStartExeName: "Arknights",
			gameStartParams: []
		)
	}
#endif
