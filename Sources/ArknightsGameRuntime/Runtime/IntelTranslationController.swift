// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation
import Observation

// Lifecycle state lives in `LauncherLifecycleStore` so launch and setup share one readiness
// source without this feature depending on the root launcher model.
@MainActor
@Observable
package final class IntelTranslationController {
	private let lifecycle: LauncherLifecycleStore
	private let runtimeLane: @MainActor () -> RuntimeLane
	private let checkIntelTranslation: @Sendable () async -> IntelTranslationCheck
	private let installRosettaSystemSoftware:
		@Sendable () async throws -> IntelTranslationProcessResult
	private let log: LauncherLog

	// The task handles are deliberately unobserved: they only deduplicate in-flight work and are
	// cancelled on teardown. The user-visible state remains in the lifecycle store.
	@ObservationIgnored private let checkSlot = TaskSlot()
	@ObservationIgnored private var installationTask:
		Task<IntelTranslationProcessResult, any Error>?
	@ObservationIgnored private var installationID: UUID?

	package init(
		lifecycle: LauncherLifecycleStore,
		runtimeLane: @escaping @MainActor () -> RuntimeLane,
		checkIntelTranslation: @escaping @Sendable () async -> IntelTranslationCheck = {
			await RosettaAvailability.check()
		},
		installRosettaSystemSoftware:
			@escaping @Sendable () async throws -> IntelTranslationProcessResult = {
				try await RosettaInstaller.install()
			},
		log: LauncherLog? = nil
	) {
		self.lifecycle = lifecycle
		self.runtimeLane = runtimeLane
		self.checkIntelTranslation = checkIntelTranslation
		self.installRosettaSystemSoftware = installRosettaSystemSoftware
		self.log = log ?? lifecycle.log
	}

	deinit {
		installationTask?.cancel()
	}

	package var state: IntelTranslationState {
		lifecycle.state.readiness.intelTranslation
	}
	package var allowsWine: Bool { state.allowsWine }

	@discardableResult
	package func refreshAvailability(force: Bool = false) async -> IntelTranslationState {
		// The native ARM64 runtime has no Intel translation step, so Rosetta must not
		// block launch. `.available` is the existing state that allows Wine to start.
		if runtimeLane() == .arm {
			checkSlot.invalidate()
			lifecycle.state.readiness.intelTranslation = .available
			lifecycle.state.readiness.rosettaInstallation = .idle
			updatePreflightFailure(
				for: IntelTranslationCheck(
					state: .available, diagnostics: "lane=arm intelTranslation=notRequired"))
			log.info(
				.runtime, "preflight-skipped",
				["lane": RuntimeLane.arm.rawValue, "state": "not-required"])
			return .available
		}
		if !force,
			lifecycle.state.readiness.intelTranslation != .checking,
			lifecycle.state.readiness.intelTranslation != .waitingForLauncherCheck
		{
			return lifecycle.state.readiness.intelTranslation
		}

		lifecycle.state.readiness.intelTranslation = .checking
		let running = checkSlot.replace { [weak self] token in
			guard let self else { return }
			let check = await checkIntelTranslation()
			guard !Task.isCancelled, checkSlot.owns(token) else { return }
			applyAvailabilityCheck(check)
		}
		await running.value
		return lifecycle.state.readiness.intelTranslation
	}

	/// Invalidates a probe for the old lane and clears its result before the new probe runs.
	package func runtimeLaneDidChange() {
		checkSlot.invalidate()
		lifecycle.state.readiness.intelTranslation = .checking
	}

	/// Applies real and simulated probe results through the same recovery presentation.
	package func applyAvailabilityCheck(_ check: IntelTranslationCheck) {
		lifecycle.state.readiness.intelTranslation = check.state
		if check.state != .rosettaMissing {
			lifecycle.state.readiness.rosettaInstallation = .idle
		}
		updatePreflightFailure(for: check)
		log.info(
			.runtime, "preflight",
			["state": check.state.diagnosticName, "detail": check.diagnostics])
	}

	// A stale awaiter must not clear the handle of a newer installation.
	private func clearInstallation(ownedBy operationID: UUID) {
		guard installationID == operationID else { return }
		installationTask = nil
		installationID = nil
	}

	@discardableResult
	package func installRosetta() async -> IntelTranslationState {
		guard lifecycle.state.readiness.intelTranslation == .rosettaMissing else {
			return lifecycle.state.readiness.intelTranslation
		}

		let operationID = installationID ?? UUID()
		installationID = operationID
		lifecycle.state.readiness.rosettaInstallation = .installing
		let task: Task<IntelTranslationProcessResult, any Error>
		if let installationTask {
			task = installationTask
		} else {
			task = Task { [installRosettaSystemSoftware] in
				try await installRosettaSystemSoftware()
			}
			installationTask = task
		}

		do {
			let result = try await task.value
			clearInstallation(ownedBy: operationID)
			let output = Self.boundedDiagnostics(result.output)
			log.info(
				.runtime, "rosetta-install-finished",
				["result": result.status, "output": output])
			guard result.status == 0 else {
				let message =
					String(
						localized:
							"Apple’s installer exited with status \(String(result.status)). Use the Terminal command below or check the launcher log for details."
					)
				lifecycle.state.readiness.rosettaInstallation = .failed(message)
				presentRosettaFailure(
					message: message,
					diagnostic: "Rosetta installer exited with status \(result.status): \(output)",
					id: operationID
				)
				return lifecycle.state.readiness.intelTranslation
			}
			lifecycle.state.readiness.rosettaInstallation = .idle
			return await refreshAvailability(force: true)
		} catch is CancellationError {
			clearInstallation(ownedBy: operationID)
			lifecycle.state.readiness.rosettaInstallation = .idle
			return lifecycle.state.readiness.intelTranslation
		} catch {
			clearInstallation(ownedBy: operationID)
			let message =
				String(
					localized:
						"Apple’s Rosetta installer could not start. Use the Terminal command below or check the launcher log for details."
				)
			lifecycle.state.readiness.rosettaInstallation = .failed(message)
			log.error(.runtime, "rosetta-install-failed", error: error)
			presentRosettaFailure(
				message: message,
				diagnostic: error.localizedDescription,
				id: operationID
			)
			return lifecycle.state.readiness.intelTranslation
		}
	}

	@discardableResult
	package func retryRosettaFailure(id: UUID) -> Bool {
		guard let failure = lifecycle.state.presentation.failure, failure.id == id else {
			return false
		}
		guard failure.context.operation == .rosettaInstallation else { return false }
		guard failure.actions.contains(.retry), canInstallRosetta else { return false }
		guard lifecycle.consumeFailure(id: id) != nil else { return false }
		Task { [weak self, log] in
			log.info(
				.runtime, "recovery-selected",
				["action": "retry", "operation": "rosetta-installation"])
			_ = await self?.installRosetta()
		}
		return true
	}

	@discardableResult
	package func retryAvailabilityFailure(id: UUID) -> Bool {
		guard let failure = lifecycle.state.presentation.failure, failure.id == id else {
			return false
		}
		guard failure.context.operation == .intelTranslationPreflight else { return false }
		guard failure.actions.contains(.retry), lifecycle.activity == .idle else { return false }
		guard lifecycle.consumeFailure(id: id) != nil else { return false }
		Task { [weak self, log] in
			log.info(
				.runtime, "recovery-selected",
				["action": "retry", "operation": "intel-translation-preflight"])
			_ = await self?.refreshAvailability(force: true)
		}
		return true
	}

	package var statusDetail: String? {
		if lifecycle.state.readiness.rosettaInstallation.isInstalling {
			return String(
				localized:
					"Apple’s software update tool is installing the Intel compatibility layer."
			)
		}
		if let failure = lifecycle.state.readiness.rosettaInstallation.failureMessage {
			return failure
		}
		return switch lifecycle.state.readiness.intelTranslation {
		case .waitingForLauncherCheck, .checking:
			String(localized: "The launcher is verifying that the x86_64 runtime can start.")
		case .available:
			nil
		case .rosettaMissing:
			String(localized: "Install Rosetta 2, then check again.")
		case .gameTestModeEnabled:
			String(
				localized:
					"On macOS 27 beta, Legacy Game Test Mode disables Rosetta 2. If it is enabled, turn it off, restart your Mac, then check again."
			)
		case .unavailable:
			String(
				localized:
					"macOS could not start an Intel test process. Check Rosetta 2, restart your Mac, then check again."
			)
		case .unsupportedOS:
			String(
				localized:
					"Rosetta 2 is not available on macOS 28 and later. Switch to the ARM64 runtime in Settings → Runtime."
			)
		}
	}

	package var canInstallRosetta: Bool {
		lifecycle.state.readiness.intelTranslation == .rosettaMissing
			&& !lifecycle.state.readiness.rosettaInstallation.isInstalling
	}

	var launchError: GameRuntimeError {
		switch lifecycle.state.readiness.intelTranslation {
		case .rosettaMissing:
			.rosettaMissing
		case .gameTestModeEnabled:
			.rosettaDisabledByGameTestMode
		case .unsupportedOS:
			.intelTranslationUnsupported
		case .waitingForLauncherCheck, .checking, .available, .unavailable:
			.intelTranslationUnavailable
		}
	}

	private static func boundedDiagnostics(_ output: String) -> String {
		let normalized = output.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !normalized.isEmpty else { return "empty" }
		return String(normalized.prefix(AppConstants.IO.processDiagnosticMaximumCharacters))
	}

	private func updatePreflightFailure(for check: IntelTranslationCheck) {
		if check.state == .available {
			if lifecycle.state.presentation.failure?.context.operation == .intelTranslationPreflight
			{
				lifecycle.clearFailure()
			}
			return
		}
		guard lifecycle.state.readiness.installPresence.isInstalled else { return }
		guard check.state != .waitingForLauncherCheck, check.state != .checking else { return }
		guard
			lifecycle.state.presentation.failure == nil
				|| lifecycle.state.presentation.failure?.context.operation
					== .intelTranslationPreflight
		else { return }

		let error = launchError
		let isRosettaMissing = check.state == .rosettaMissing
		let existingID =
			lifecycle.state.presentation.failure?.message == error.errorDescription
			? lifecycle.state.presentation.failure?.id
			: nil
		lifecycle.presentFailure(
			message: error.errorDescription
				?? String(
					localized:
						"The operation could not be completed because of an unexpected error."),
			id: existingID ?? UUID(),
			code: isRosettaMissing ? .rosettaMissing : .intelTranslationBlocked,
			context: SupportContext(operation: .intelTranslationPreflight, region: nil),
			canRepair: false,
			leadingActions: isRosettaMissing ? [.installRosetta] : [],
			blocksGameLaunch: true,
			diagnostic: check.diagnostics
		)
	}

	private func presentRosettaFailure(message: String, diagnostic: String, id: UUID) {
		lifecycle.presentFailure(
			message: message,
			id: id,
			code: .rosettaMissing,
			context: SupportContext(operation: .rosettaInstallation, region: nil),
			canRepair: false,
			blocksGameLaunch: true,
			diagnostic: diagnostic
		)
	}
}
