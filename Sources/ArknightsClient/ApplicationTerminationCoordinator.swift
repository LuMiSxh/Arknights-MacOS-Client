// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsLauncherUI

/// Routes every quit path (menu, Command-Q, Apple Event, menu bar) through launcher presentation
/// and Sparkle update policy before asking AppKit to terminate.
@MainActor
final class ApplicationTerminationCoordinator: NSObject {
	weak var launcherUpdater: LauncherUpdaterController?
	var terminateApplication: () -> Void = { NSApp?.terminate(nil) }
	var stopGame: (() -> Void)?
	var isGameRunning: () -> Bool = { false }
	var confirmQuitWhileGameRuns: () -> Bool = {
		ApplicationTerminationCoordinator.presentQuitConfirmation()
	}
	var blockingPresentationForQuit: (() -> LauncherPresentationDestination?)?
	var dismissPresentationForQuit: (() -> Void)?
	private var quitSheetObserver: Any?
	private var quitSheetDetachTask: Task<Void, Never>?

	func install() {
		patchQuitMenuItem()
		installQuitKeyMonitor()
		installQuitEventHandler()
	}

	func applicationWillTerminate() {
		stopGame?()
	}

	// A key SwiftUI sheet can prevent the default nil target from reaching NSApp.
	func patchQuitMenuItem() {
		guard
			let item = NSApp?.mainMenu?.items.lazy.compactMap({ $0.submenu }).flatMap(\.items)
				.first(where: { $0.action == #selector(NSApplication.terminate(_:)) })
		else { return }
		item.target = self
		item.action = #selector(requestQuitFromMenu)
	}

	// A key sheet can also bypass the menu item's Command-Q dispatch.
	private func installQuitKeyMonitor() {
		_ = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
			guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
				event.charactersIgnoringModifiers?.lowercased() == "q"
			else { return event }
			self?.requestQuitFromMenu()
			return nil
		}
	}

	// AppKit rejects quit Apple Events with an attached sheet before delegate policy runs.
	private func installQuitEventHandler() {
		NSAppleEventManager.shared().setEventHandler(
			self,
			andSelector: #selector(handleQuitEvent(_:withReplyEvent:)),
			forEventClass: AEEventClass(kCoreEventClass),
			andEventID: AEEventID(kAEQuitApplication)
		)
	}

	@objc private func handleQuitEvent(
		_ event: NSAppleEventDescriptor, withReplyEvent _: NSAppleEventDescriptor
	) {
		// Logout, restart, and shutdown attach a quit reason; the launcher never vetoes them.
		let isSystemInitiated =
			event.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason)) != nil
		requestQuit(isSystemInitiated: isSystemInitiated)
	}

	@objc private func requestQuitFromMenu() {
		requestQuit(isSystemInitiated: false)
	}

	/// A button in a modal notice, which must close the sheet before AppKit accepts quitting.
	func requestQuitFromApplication() {
		requestQuit(isSystemInitiated: false)
	}

	private func requestQuit(isSystemInitiated: Bool) {
		if !isSystemInitiated, let installationID = launcherUpdater?.installationID {
			guard launcherUpdater?.canTerminateForUpdate == true else { return }
			dismissPresentationForQuit?()
			terminateOnceSheetDetaches(installationID: installationID)
			return
		}
		let presentation = blockingPresentationForQuit?()
		if case .update = presentation, !isSystemInitiated {
			// Sparkle owns this prompt and may send its own quit requests while it is visible.
			return
		}
		// Quitting stops the game, so a user-initiated quit asks first.
		if !isSystemInitiated, isGameRunning(), !confirmQuitWhileGameRuns() { return }
		switch presentation {
		case .none:
			terminateApplication()
		case .settings, .devImport, .failure, .popup, .update:
			dismissPresentationForQuit?()
			terminateOnceSheetDetaches()
		}
	}

	private static func presentQuitConfirmation() -> Bool {
		NSApp?.activate(ignoringOtherApps: true)
		let alert = NSAlert()
		let appName = AppBuildProfile.current.applicationDisplayName
		alert.messageText = String(
			localized: "Quit \(appName)?",
			comment: "Quit confirmation title: %1$@ is the app name ('Arknights Client')."
		)
		alert.informativeText = String(localized: "Quitting also stops the running game.")
		alert.addButton(withTitle: String(localized: "Quit"))
		alert.addButton(withTitle: String(localized: "Cancel"))
		return alert.runModal() == .alertFirstButtonReturn
	}

	private func terminateOnceSheetDetaches(installationID: UUID? = nil) {
		if let installationID {
			guard launcherUpdater?.installationID == installationID,
				launcherUpdater?.canTerminateForUpdate == true
			else { return }
		}
		guard NSApp?.windows.contains(where: { $0.attachedSheet != nil }) == true else {
			terminateApplication()
			return
		}
		// SwiftUI clears presentation state before AppKit detaches the sheet, so wait for
		// the sheet-end event. The one-shot timeout covers the event never arriving.
		guard quitSheetObserver == nil else { return }
		quitSheetObserver = NotificationCenter.default.addObserver(
			forName: NSWindow.didEndSheetNotification, object: nil, queue: .main
		) { [weak self] _ in
			MainActor.assumeIsolated {
				self?.sheetDidEnd(installationID: installationID)
			}
		}
		quitSheetDetachTask = Task { [weak self] in
			do {
				try await Task.sleep(for: AppConstants.Timeouts.quitSheetDetachTimeout)
			} catch {
				return
			}
			self?.quitAfterSheetTimeout(installationID: installationID)
		}
	}

	private func sheetDidEnd(installationID: UUID?) {
		guard NSApp?.windows.contains(where: { $0.attachedSheet != nil }) != true else { return }
		terminateOnce(installationID: installationID)
	}

	private func quitAfterSheetTimeout(installationID: UUID?) {
		// The bounded fallback proceeds even when a sheet is still attached.
		terminateOnce(installationID: installationID)
	}

	// The observer doubles as the arming token: the first path to reach this removes it,
	// so the other path can no longer terminate twice.
	private func terminateOnce(installationID: UUID?) {
		guard let observer = quitSheetObserver else { return }
		NotificationCenter.default.removeObserver(observer)
		quitSheetObserver = nil
		quitSheetDetachTask?.cancel()
		quitSheetDetachTask = nil
		if let installationID {
			guard launcherUpdater?.installationID == installationID,
				launcherUpdater?.canTerminateForUpdate == true
			else { return }
		}
		terminateApplication()
	}
}
