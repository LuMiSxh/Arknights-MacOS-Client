// SPDX-License-Identifier: MPL-2.0

import Foundation
import Observation

/// Owns launcher state that spans otherwise independent features. Feature controllers use this
/// store for mutually exclusive activity and user-facing presentation, but never depend on the
/// root composition model.
@MainActor
@Observable
package final class LauncherLifecycleStore {
	package var state: LauncherState
	package let log: LauncherLog
	package private(set) var isLauncherUpdatePending = false
	private var activityObservers: [UUID: () -> Void] = [:]
	private var failureObservers: [UUID: (LauncherFailurePresentation) -> Void] = [:]
	private var currentLease: ActivityLease?

	package var activity: LauncherActivity {
		if isLauncherUpdatePending, state.activity == .idle {
			return .maintaining(.updatingLauncher)
		}
		return state.activity
	}

	private func applyActivity(_ newValue: LauncherActivity) {
		guard state.activity != newValue else { return }
		state.activity = newValue
		notifyActivityObservers()
	}

	private func notifyActivityObservers() {
		for observer in Array(activityObservers.values) {
			observer()
		}
	}

	/// Claims the exclusive activity. Returns nil while another activity or a launcher update runs.
	package func begin(_ activity: LauncherActivity) -> ActivityLease? {
		guard canBeginExclusiveActivity else { return nil }
		let lease = ActivityLease()
		currentLease = lease
		applyActivity(activity)
		return lease
	}

	/// Changes the activity for the lease holder. A stale lease changes nothing and returns false.
	@discardableResult
	package func update(_ lease: ActivityLease, to activity: LauncherActivity) -> Bool {
		guard currentLease == lease else { return false }
		applyActivity(activity)
		return true
	}

	/// Releases the activity for the lease holder. A stale lease changes nothing and returns false.
	@discardableResult
	package func end(_ lease: ActivityLease) -> Bool {
		guard currentLease == lease else { return false }
		currentLease = nil
		applyActivity(.idle)
		return true
	}

	#if DEBUG
		/// Sets the activity without a lease and invalidates any lease. For developer simulation and tests.
		package func simulateActivity(_ activity: LauncherActivity) {
			currentLease = nil
			applyActivity(activity)
		}
	#endif

	/// The underlying activity excludes the Sparkle update gate itself.
	package var hasActiveActivity: Bool { state.activity != .idle }
	package var canBeginExclusiveActivity: Bool { !hasActiveActivity && !isLauncherUpdatePending }

	package init(
		state: LauncherState = LauncherState(),
		log: LauncherLog
	) {
		self.state = state
		self.log = log
	}

	package func setStatus(_ status: LauncherStatus, clearsFailure: Bool = true) {
		state.presentation.status = status
		if clearsFailure,
			state.presentation.failure?.context.operation != .intelTranslationPreflight
		{
			state.presentation.failure = nil
		}
	}

	package func clearFailure() {
		state.presentation.failure = nil
	}

	/// Re-adopts a failure the UI still presents after lifecycle state was cleared during a swap.
	package func restoreFailure(_ failure: LauncherFailurePresentation) {
		state.presentation.failure = failure
	}

	package func beginLauncherUpdate() {
		guard !isLauncherUpdatePending else { return }
		isLauncherUpdatePending = true
		notifyActivityObservers()
	}

	package func finishLauncherUpdate() {
		guard isLauncherUpdatePending else { return }
		isLauncherUpdatePending = false
		notifyActivityObservers()
	}

	@discardableResult
	package func observeActivityChanges(_ observer: @escaping () -> Void) -> UUID {
		let id = UUID()
		activityObservers[id] = observer
		return id
	}

	package func removeActivityObserver(_ id: UUID) {
		activityObservers[id] = nil
	}

	@discardableResult
	package func observeFailurePresentations(
		_ observer: @escaping (LauncherFailurePresentation) -> Void
	) -> UUID {
		let id = UUID()
		failureObservers[id] = observer
		return id
	}

	package func removeFailureObserver(_ id: UUID) {
		failureObservers[id] = nil
	}

	package func show(
		_ error: any Error,
		context: String? = nil,
		blocksGameLaunch: Bool = false
	) {
		let message = launcherUserMessage(for: error)
		let code = Self.supportCode(for: error)
		let failure = LauncherFailurePresentation(
			id: UUID(), message: message, code: code,
			context: SupportContext(operation: .launcher, region: nil),
			actions: code == nil ? [.reportProblem] : [.openTroubleshooting, .reportProblem],
			blocksGameLaunch: blocksGameLaunch
		)
		let diagnostic = launcherDiagnosticDescription(for: error)
		let logMessage = context.map { "\($0): \(diagnostic)" } ?? diagnostic
		presentFailure(failure, diagnostic: logMessage)
	}

	package static func supportCode(for error: any Error) -> SupportCode? {
		switch error {
		case let provider as any SupportCodeProviding:
			provider.supportCode
		case is CocoaError, is POSIXError:
			.localFileFailed
		default:
			nil
		}
	}

	/// Builds the recovery actions and presents `error`. Retry and Repair follow the catalog
	/// flags of `code`; `allowsRetry` and `canRepair` add the caller's state.
	package func presentFailure(
		_ error: any Error,
		id: UUID,
		code: SupportCode?,
		context: SupportContext,
		canRepair: Bool,
		allowsRetry: Bool = true,
		blocksGameLaunch: Bool
	) {
		presentFailure(
			message: launcherUserMessage(for: error),
			id: id,
			code: code,
			context: context,
			canRepair: canRepair,
			allowsRetry: allowsRetry,
			blocksGameLaunch: blocksGameLaunch,
			diagnostic: launcherDiagnosticDescription(for: error)
		)
	}

	/// Presents an explicit message. Actions still come from `recoveryActions`; `leadingActions`
	/// adds site-only actions in front of them.
	package func presentFailure(
		message: String,
		id: UUID,
		code: SupportCode?,
		context: SupportContext,
		canRepair: Bool,
		allowsRetry: Bool = true,
		leadingActions: [RecoveryAction] = [],
		blocksGameLaunch: Bool,
		diagnostic: String
	) {
		presentFailure(
			LauncherFailurePresentation(
				id: id,
				message: message,
				code: code,
				context: context,
				actions: leadingActions
					+ Self.recoveryActions(
						for: code,
						canRepair: canRepair,
						allowsRetry: allowsRetry
					),
				blocksGameLaunch: blocksGameLaunch
			),
			diagnostic: diagnostic
		)
	}

	package static func recoveryActions(
		for code: SupportCode?,
		canRepair: Bool,
		allowsRetry: Bool = true
	) -> [RecoveryAction] {
		var actions: [RecoveryAction] = []
		if allowsRetry, code?.allowsRetry ?? true { actions.append(.retry) }
		if code != nil { actions.append(.openTroubleshooting) }
		if canRepair, code?.allowsRepair == true { actions.append(.repair) }
		actions.append(.reportProblem)
		return actions
	}

	@discardableResult
	package func presentFailure(
		_ failure: LauncherFailurePresentation,
		diagnostic: String
	) -> Bool {
		if let presented = state.presentation.failure,
			presented.id == failure.id || isFailedStopOfStoppingSession(presented)
		{
			log.warning(
				.app, "failure-suppressed",
				[
					"code": failure.code?.rawValue,
					"operation": failure.context.operation.rawValue,
					"detail": diagnostic,
				])
			return false
		}
		state.presentation.failure = failure
		for observer in Array(failureObservers.values) {
			observer(failure)
		}
		log.error(
			.app, "failure-presented",
			[
				"code": failure.code?.rawValue,
				"operation": failure.context.operation.rawValue,
				"detail": diagnostic,
			])
		return true
	}

	/// The Retry of this failure is the only way to end a session that is stuck in `stoppingGame`.
	private func isFailedStopOfStoppingSession(_ failure: LauncherFailurePresentation) -> Bool {
		guard case .stoppingGame(let sessionID, _) = state.activity else { return false }
		return failure.context.operation == .runtimeStop && failure.id == sessionID
	}

	@discardableResult
	package func consumeFailure(id: UUID) -> LauncherFailurePresentation? {
		guard state.presentation.failure?.id == id else { return nil }
		defer { state.presentation.failure = nil }
		return state.presentation.failure
	}
}

// An error that knows which support code describes it, so lifecycle code need not name feature errors.
package protocol SupportCodeProviding: Error {
	var supportCode: SupportCode? { get }
}

/// Proof that one operation owns the launcher's exclusive activity.
/// `LauncherLifecycleStore` rejects any change that carries a lease it did not issue last.
package struct ActivityLease: Hashable, Sendable {
	let token: UUID

	init(token: UUID = UUID()) {
		self.token = token
	}
}
