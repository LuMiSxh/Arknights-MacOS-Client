// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import ArknightsGameRuntime
import Foundation
import Observation

/// Coordinates main-window visibility, Dock activation policy, and menu bar presence across
/// normal launches, "After launching" hiding, and "Skip launcher on startup".
@MainActor
@Observable
package final class LauncherWindowController {
	/// Action taken when the active game session ends cleanly while the launcher window is closed.
	package enum SessionClosePolicy: Equatable, Sendable {
		case keepOpen
		case reopenLauncher
		case quitOnCleanExit
	}

	/// True when this process started with "Skip launcher on startup" and suppressed the window.
	package let startsHeadless: Bool
	/// True until headless startup either starts the game or falls back to the launcher window.
	package private(set) var isHeadlessStartupInProgress: Bool
	/// True while the launcher window is hidden (headless startup or hidden behind a running game).
	package private(set) var isHeadless: Bool
	/// True while the main launcher window is mounted on screen.
	package private(set) var isMainWindowVisible: Bool
	/// Increments whenever a programmatic window open or close is requested.
	package private(set) var presentationRevision = 0
	/// True when the user explicitly opened the launcher during headless startup.
	package private(set) var userInterruptedHeadlessStartup = false
	package private(set) var sessionClosePolicy: SessionClosePolicy = .keepOpen

	/// True while the top menu bar item should be shown.
	package var showsMenuBarItem: Bool { isHeadless }
	/// True when closing the last window must keep the process alive.
	package var keepsApplicationAliveWithoutWindows: Bool {
		isHeadless || isHeadlessStartupInProgress || lifecycle.activity.isGameActive
	}

	@ObservationIgnored package var applyActivationPolicy: (Bool) -> Void = { _ in }
	@ObservationIgnored package var hasBlockingModalPresentation: () -> Bool = { false }
	@ObservationIgnored package var openSettingsInWindow: () -> Void = {}
	@ObservationIgnored package var requestApplicationQuit: () -> Void = {}

	@ObservationIgnored private var openMainWindowAction: (() -> Void)?
	@ObservationIgnored private var closeMainWindowAction: (() -> Void)?
	@ObservationIgnored private var desiredWindowVisible: Bool
	@ObservationIgnored private var hidingWindowInstanceID: UUID?
	@ObservationIgnored private var pendingSettingsOpen = false
	@ObservationIgnored private var activeWindowInstanceID: UUID?
	@ObservationIgnored private var observedRunningSessionID: UUID?
	@ObservationIgnored private var activityObserverID: UUID?
	@ObservationIgnored private var failureObserverID: UUID?

	private let lifecycle: LauncherLifecycleStore
	private let settings: LauncherPreferencesController

	package init(
		lifecycle: LauncherLifecycleStore,
		settings: LauncherPreferencesController,
		startsHeadless: Bool
	) {
		self.lifecycle = lifecycle
		self.settings = settings
		self.startsHeadless = startsHeadless
		isHeadlessStartupInProgress = startsHeadless
		isHeadless = startsHeadless
		isMainWindowVisible = !startsHeadless
		desiredWindowVisible = !startsHeadless
		activityObserverID = lifecycle.observeActivityChanges { [weak self] in
			self?.activityDidChange()
		}
		failureObserverID = lifecycle.observeFailurePresentations { [weak self] _ in
			self?.failureWasPresented()
		}
	}

	isolated deinit {
		if let activityObserverID { lifecycle.removeActivityObserver(activityObserverID) }
		if let failureObserverID { lifecycle.removeFailureObserver(failureObserverID) }
	}

	/// Applies the initial Dock activation policy once the application finishes launching.
	package func applyInitialActivationPolicy() {
		applyActivationPolicy(!isHeadless)
	}

	/// Connects the SwiftUI scene's open/dismiss window actions and reconciles any pending
	/// open or close request made before the scene was ready.
	package func registerWindowActions(
		open: @escaping () -> Void,
		close: @escaping () -> Void
	) {
		openMainWindowAction = open
		closeMainWindowAction = close
		if desiredWindowVisible, !isMainWindowVisible {
			applyActivationPolicy(true)
			open()
		} else if !desiredWindowVisible, isMainWindowVisible {
			hidingWindowInstanceID = activeWindowInstanceID
			close()
			applyActivationPolicy(false)
		}
	}

	/// Called when `ContentView` appears inside the main window.
	package func mainWindowDidAppear(instanceID: UUID) {
		activeWindowInstanceID = instanceID
		isMainWindowVisible = true
		desiredWindowVisible = true
		if isHeadless {
			isHeadless = false
			applyActivationPolicy(true)
		}
		if pendingSettingsOpen {
			pendingSettingsOpen = false
			openSettingsInWindow()
		}
	}

	/// Called when `ContentView` disappears (either because of a hide or a user-initiated close).
	package func mainWindowDidClose(instanceID: UUID) {
		if hidingWindowInstanceID == instanceID {
			hidingWindowInstanceID = nil
			if activeWindowInstanceID == instanceID {
				activeWindowInstanceID = nil
				isMainWindowVisible = false
				openSettingsInWindow = {}
				hasBlockingModalPresentation = { false }
			}
			return
		}
		guard activeWindowInstanceID == instanceID else { return }
		activeWindowInstanceID = nil
		isMainWindowVisible = false
		openSettingsInWindow = {}
		hasBlockingModalPresentation = { false }
		// Closing the launcher window while a game runs moves controls to the menu bar instead
		// of terminating the running game session.
		if lifecycle.activity.isGameActive {
			desiredWindowVisible = false
			isHeadless = true
			sessionClosePolicy =
				settings.afterLaunchBehavior == .hideAndQuit ? .quitOnCleanExit : .reopenLauncher
			applyActivationPolicy(false)
		}
	}

	/// Finishes the headless startup phase once startup either launches the game or decides the
	/// launcher window needs to be shown.
	package func completeHeadlessStartup(launched: Bool) {
		guard isHeadlessStartupInProgress else { return }
		isHeadlessStartupInProgress = false
		if launched {
			sessionClosePolicy = .quitOnCleanExit
		} else {
			revealLauncher()
		}
	}

	/// Ends headless startup after the user explicitly opened the launcher before auto-launch ran.
	package func clearHeadlessStartup() {
		isHeadlessStartupInProgress = false
	}

	/// Records that an external launch (Dock menu or notification) started while headless.
	package func markExternalHeadlessLaunchStarted() {
		isHeadlessStartupInProgress = false
		if !isMainWindowVisible {
			sessionClosePolicy = .quitOnCleanExit
		}
	}

	/// Reveals the main launcher window, restores the regular Dock icon, and hides the menu bar.
	package func revealLauncher(openSettings: Bool = false) {
		if isHeadlessStartupInProgress {
			userInterruptedHeadlessStartup = true
			isHeadlessStartupInProgress = false
		}
		// Once the user opens the launcher window explicitly, never auto-quit when the game exits.
		sessionClosePolicy = .keepOpen
		isHeadless = false
		desiredWindowVisible = true
		presentationRevision &+= 1
		applyActivationPolicy(true)
		if openSettings {
			if isMainWindowVisible {
				openSettingsInWindow()
			} else {
				pendingSettingsOpen = true
			}
		}
		openMainWindowAction?()
	}

	/// Handles the completion of a game session after cleanup, SDK log collection, and Game Mode
	/// teardown finish.
	package func gameSessionDidEnd(_ outcome: GameSessionEndOutcome) {
		observedRunningSessionID = nil
		let policy = sessionClosePolicy
		sessionClosePolicy = .keepOpen
		if outcome.hadFailure || lifecycle.state.presentation.failure != nil {
			if isHeadless || !isMainWindowVisible {
				revealLauncher()
			}
			return
		}
		guard !isMainWindowVisible else { return }
		switch policy {
		case .quitOnCleanExit:
			requestApplicationQuit()
		case .reopenLauncher, .keepOpen:
			revealLauncher()
		}
	}

	/// Short status line shown at the top of the menu bar menu while headless.
	package func menuBarStatusText(region: GameRegion) -> String {
		if isHeadlessStartupInProgress {
			if lifecycle.state.refresh.isChecking {
				return "Checking for updates…"
			}
			return "Starting Arknights…"
		}
		switch lifecycle.activity {
		case .preparingGame:
			return "Preparing \(region.displayName)…"
		case .launchingGame:
			return "Starting \(region.displayName)…"
		case .runningGame:
			return "Playing \(region.displayName)"
		case .stoppingGame:
			return "Stopping \(region.displayName)…"
		case .idle, .maintaining, .installing:
			return "Arknights Client"
		}
	}

	private func activityDidChange() {
		guard case .runningGame(let sessionID, _) = lifecycle.activity else { return }
		guard observedRunningSessionID != sessionID else { return }
		observedRunningSessionID = sessionID
		guard isMainWindowVisible, !hasBlockingModalPresentation() else { return }
		switch settings.afterLaunchBehavior {
		case .keepOpen:
			sessionClosePolicy = .keepOpen
		case .hide:
			sessionClosePolicy = .reopenLauncher
			hideMainWindow()
		case .hideAndQuit:
			sessionClosePolicy = .quitOnCleanExit
			hideMainWindow()
		}
	}

	private func failureWasPresented() {
		guard isHeadless || isHeadlessStartupInProgress else { return }
		revealLauncher()
	}

	private func hideMainWindow() {
		desiredWindowVisible = false
		isHeadless = true
		hidingWindowInstanceID = activeWindowInstanceID
		presentationRevision &+= 1
		if let closeMainWindowAction {
			closeMainWindowAction()
		} else {
			activeWindowInstanceID = nil
			hidingWindowInstanceID = nil
			isMainWindowVisible = false
		}
		applyActivationPolicy(false)
	}
}
