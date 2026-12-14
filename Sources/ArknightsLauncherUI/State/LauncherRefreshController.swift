// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsCustomization
import ArknightsGameInstallation
import Foundation
import Observation

@MainActor
@Observable
final class LauncherRefreshController {
	var branding: LauncherBranding?
	var canSwitchRegion: Bool { lifecycle.activity.allowsRegionSwitch }

	private let lifecycle: LauncherLifecycleStore
	private let installation: InstallationController
	private let customization: CustomizationController
	private let communication: LauncherCommunicationController
	private let settings: LauncherPreferencesController
	private let api: any LauncherAPIProviding
	private let log: LauncherLog
	@ObservationIgnored private var refreshTask: Task<Void, Never>?
	// Metadata results are accepted only while this slot owns the observable refresh state.
	@ObservationIgnored private let metadataSlot = TaskSlot()
	// Starting or cancelling a refresh invalidates the slot before any older asset task can finish.
	@ObservationIgnored private let brandingSlot = TaskSlot()

	init(
		lifecycle: LauncherLifecycleStore,
		installation: InstallationController,
		customization: CustomizationController,
		communication: LauncherCommunicationController,
		settings: LauncherPreferencesController,
		api: any LauncherAPIProviding,
		log: LauncherLog
	) {
		self.lifecycle = lifecycle
		self.installation = installation
		self.customization = customization
		self.communication = communication
		self.settings = settings
		self.api = api
		self.log = log
	}

	deinit {
		refreshTask?.cancel()
	}

	@discardableResult
	func startRefresh(forceGameUpdateCheck: Bool = false) -> Task<Void, Never> {
		brandingSlot.invalidate()
		let refreshID = UUID()
		lifecycle.state.refresh = .checking(requestID: refreshID)
		let task = metadataSlot.replace { [weak self] token in
			guard let self else { return }
			await refresh(
				forceGameUpdateCheck: forceGameUpdateCheck, refreshID: refreshID, token: token)
		}
		refreshTask = task
		return task
	}

	func cancelRefresh() {
		metadataSlot.invalidate()
		brandingSlot.invalidate()
		refreshTask = nil
		lifecycle.state.refresh = .idle
	}

	func waitForCurrentRefresh() async {
		await refreshTask?.value
	}

	// Stops metadata work because installation has exclusive ownership of the network and
	// lifecycle state. The current region's already-started branding task remains valid and
	// may finish applying its assets before the next normal refresh replaces it.
	func cancelForInstallationStart() {
		metadataSlot.invalidate()
		refreshTask = nil
		lifecycle.state.refresh = .idle
	}

	func checkGameUpdates() {
		guard lifecycle.canBeginExclusiveActivity, !installation.isDownloading else { return }
		lifecycle.state.refresh = .idle
		startRefresh(forceGameUpdateCheck: true)
	}

	@discardableResult
	func retryConfigurationFailure(id: UUID) -> Bool {
		guard let failure = lifecycle.state.presentation.failure, failure.id == id else {
			return false
		}
		guard failure.actions.contains(.retry), lifecycle.canBeginExclusiveActivity else {
			return false
		}
		guard failure.context.operation == .configurationRefresh else { return false }
		guard failure.context.region == installation.region.supportRegion else { return false }
		guard lifecycle.consumeFailure(id: id) != nil else { return false }
		log.info(
			.refresh, "recovery-selected",
			[
				"action": "retry", "operation": "configuration-refresh",
				"server": installation.region.rawValue,
			])
		lifecycle.state.refresh = .idle
		startRefresh(forceGameUpdateCheck: true)
		return true
	}

	@discardableResult
	func selectRegion(_ newRegion: GameRegion) -> Bool {
		guard installation.selectRegion(newRegion) else { return false }
		lifecycle.state.refresh = .checking(requestID: nil)
		branding = nil
		customization.restoreOfficialLogo(for: newRegion)
		communication.resetPresentedNotice()
		lifecycle.setStatus(.checking)
		log.info(.settings, "server-switched", ["server": newRegion.rawValue])
		startRefresh()
		return true
	}

	private func refresh(
		forceGameUpdateCheck: Bool, refreshID: UUID, token: TaskSlot.Token
	) async {
		guard isCurrentRefresh(refreshID, token) else { return }
		log.debug(.refresh, "started", ["server": installation.region.rawValue])
		let region = installation.region
		await installation.updateInstalledState().value
		guard isCurrentRefresh(refreshID, token) else { return }
		if lifecycle.activity == .idle { lifecycle.setStatus(.checking) }
		_ = await customization.loadCustomArtwork()
		guard isCurrentRefresh(refreshID, token) else { return }
		let customArtworkGeneration = customization.customArtworkGeneration
		let brandingTask = Task<LauncherBranding?, Never> { [api, log] in
			do {
				return try await api.branding(region: region)
			} catch is CancellationError {
				return nil
			} catch {
				log.warning(
					.refresh, "branding-failed", ["server": region.rawValue], error: error)
				return nil
			}
		}
		defer { brandingTask.cancel() }

		if !installation.isInstalled || settings.automaticallyChecksGameUpdates
			|| forceGameUpdateCheck
		{
			do {
				let fetchedConfiguration = try await api.gameConfiguration(region: region)
				guard isCurrentRefresh(refreshID, token) else { return }
				installation.configuration = fetchedConfiguration
				installation.updateGameAvailability()
			} catch is CancellationError {
				return
			} catch {
				guard isCurrentRefresh(refreshID, token) else { return }
				if !installation.isInstalled || forceGameUpdateCheck {
					metadataSlot.invalidate()
					lifecycle.state.refresh = .idle
					presentConfigurationFailure(
						error,
						id: refreshID,
						region: region
					)
					return
				}
				log.warning(
					.refresh, "configuration-failed", ["server": region.rawValue],
					error: error)
			}
		}

		let fetchedBranding = await withTaskCancellationHandler {
			await brandingTask.value
		} onCancel: {
			brandingTask.cancel()
		}
		guard isCurrentRefresh(refreshID, token) else { return }
		if let currentBranding = fetchedBranding {
			branding = currentBranding
			communication.presentNoticeIfNeeded(currentBranding)
			brandingSlot.replace { [weak self] brandingToken in
				guard let self else { return }
				await loadBrandingAssets(
					currentBranding,
					region: region,
					customArtworkGeneration: customArtworkGeneration,
					token: brandingToken
				)
			}
		}

		metadataSlot.invalidate()
		lifecycle.state.refresh = .idle
		if lifecycle.activity == .idle {
			lifecycle.setStatus(
				installation.isGameUpdateAvailable
					? .updateAvailable
					: (installation.isInstalled
						? .ready : (installation.hasPartialDownload ? .paused : .install))
			)
		}
		let completedState = lifecycle.state.presentation.status.message
		log.info(
			.refresh, "completed",
			[
				"state": completedState,
				"server": region.rawValue,
				"latest": installation.configuration?.gameLatestVersion,
				"noticeEnabled": fetchedBranding?.noticePopOpen,
			])
	}

	private func presentConfigurationFailure(
		_ error: any Error,
		id: UUID,
		region: GameRegion
	) {
		let message = launcherUserMessage(for: error)
		lifecycle.presentFailure(
			LauncherFailurePresentation(
				id: id,
				message: message,
				code: (error as? any SupportCodeProviding)?.supportCode
					?? (error is URLError ? .networkUnavailable : .serviceError),
				context: SupportContext(
					operation: .configurationRefresh,
					region: region.supportRegion
				),
				actions: [.retry, .openTroubleshooting, .reportProblem],
				blocksGameLaunch: !installation.isInstalled
			),
			diagnostic: launcherDiagnosticDescription(for: error)
		)
	}

	func isCurrentRefresh(_ refreshID: UUID, _ token: TaskSlot.Token) -> Bool {
		metadataSlot.owns(token) && lifecycle.state.refresh.requestID == refreshID
			&& !Task.isCancelled
			&& !installation.isDownloading
	}

	private func loadBrandingAssets(
		_ branding: LauncherBranding,
		region: GameRegion,
		customArtworkGeneration: UInt64,
		token: TaskSlot.Token
	) async {
		let customArtworkWasPersisted = customization.hasPersistedCustomArtwork
		guard isCurrentBrandingAssetLoad(token, region: region) else { return }
		let artworkCache = customization.artworkCache
		let logoTask = Task<Data?, Never> { [artworkCache, log] in
			do {
				return try await artworkCache.officialLogoData(for: region)
			} catch {
				log.warning(
					.customization, "logo-load-failed", ["server": region.rawValue],
					error: error)
				return nil
			}
		}
		let artworkTask = Task { [artworkCache, log] in
			guard !customArtworkWasPersisted else { return nil as Data? }
			do {
				return try await artworkCache.imageData(for: branding, region: region)
			} catch is CancellationError {
				return nil
			} catch {
				log.warning(
					.customization, "artwork-load-failed", ["server": region.rawValue],
					error: error)
				return nil
			}
		}
		let logoData = await withTaskCancellationHandler {
			await logoTask.value
		} onCancel: {
			logoTask.cancel()
		}
		guard isCurrentBrandingAssetLoad(token, region: region) else {
			artworkTask.cancel()
			return
		}
		let artworkData = await withTaskCancellationHandler {
			await artworkTask.value
		} onCancel: {
			artworkTask.cancel()
		}
		guard
			isCurrentBrandingAssetLoad(token, region: region)
		else { return }
		if let logoData, let logo = await CustomizationImageIO.decodeImage(logoData) {
			guard isCurrentBrandingAssetLoad(token, region: region) else { return }
			customization.officialLogo = NSImage(cgImage: logo, size: .zero)
		}
		guard canApplyBrandingArtwork(customArtworkGeneration, region: region) else { return }
		if let artworkData,
			let decodedArtwork = await CustomizationImageIO.decodeImage(artworkData),
			let artworkCacheKey = artworkCache.cacheKey(for: branding)
		{
			guard
				isCurrentBrandingAssetLoad(token, region: region),
				canApplyBrandingArtwork(customArtworkGeneration, region: region)
			else { return }
			log.debug(.customization, "branding-artwork-applied", ["server": region.rawValue])
			customization.setHeroArtwork(
				NSImage(cgImage: decodedArtwork, size: .zero),
				themeCacheKey: CustomizationController.officialThemeCacheKey(
					for: region,
					artworkCacheKey: artworkCacheKey
				)
			)
		}
	}

	private func isCurrentBrandingAssetLoad(_ token: TaskSlot.Token, region: GameRegion) -> Bool {
		brandingSlot.owns(token) && settings.activeGame == .arknights
			&& installation.region == region && !Task.isCancelled
	}

	private func canApplyBrandingArtwork(_ generation: UInt64, region: GameRegion) -> Bool {
		guard customization.customArtworkGeneration == generation else {
			log.debug(
				.customization, "branding-artwork-skipped-stale",
				["server": region.rawValue])
			return false
		}
		guard !customization.hasPersistedCustomArtwork else {
			log.debug(
				.customization, "branding-artwork-skipped-custom",
				["server": region.rawValue])
			return false
		}
		return true
	}
}
