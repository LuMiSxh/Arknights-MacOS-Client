// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsLauncherUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
	/// Set during `ArknightsClientApp.init()` so headless launches attach the model before any
	/// window opens.
	static var bootstrapModel: LauncherViewModel?

	let termination = ApplicationTerminationCoordinator()
	let notifications = NotificationRouter()
	private let activation: ActivationPolicyController
	private var dockProgressBadge: DockProgressBadge?
	var openSettings: (() -> Void)?

	weak var model: LauncherViewModel? {
		didSet { notifications.model = model }
	}

	override init() {
		let termination = termination
		activation = ActivationPolicyController(patchQuitMenuItem: { [weak termination] in
			termination?.patchQuitMenuItem()
		})
		super.init()
		notifications.showMainWindow = { [weak self] in self?.showMainWindow() }
	}

	func applicationDidFinishLaunching(_ notification: Notification) {
		if model == nil, let pending = Self.bootstrapModel {
			Self.bootstrapModel = nil
			attach(model: pending)
		}
		if let model {
			model.windowController.applyInitialActivationPolicy()
		} else {
			activation.setActivationPolicy(regular: true)
		}
		termination.install()
		notifications.installNotificationDelegate()
	}

	func attach(model: LauncherViewModel) {
		guard self.model !== model else { return }
		self.model = model
		termination.launcherUpdater = model.communication.launcherUpdater
		termination.stopGame = { model.actions.stopGameForApplicationTermination() }
		termination.isGameRunning = { [weak model] in model?.canStopGame == true }
		dockProgressBadge = DockProgressBadge(model: model) { NSApp?.dockTile.badgeLabel = $0 }
		model.windowController.requestApplicationQuit = { [weak termination] in
			termination?.requestQuitFromApplication()
		}
		model.windowController.applyActivationPolicy = { [weak activation] isRegular in
			activation?.setActivationPolicy(regular: isRegular)
		}
		NSApp?.appearance = model.settings.launcherAppearance.nsAppearance
	}

	func applicationWillTerminate(_ notification: Notification) {
		termination.applicationWillTerminate()
	}

	// ApplicationTerminationCoordinator applies presentation policy before asking AppKit to terminate.
	func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
		.terminateNow
	}

	func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
		guard let model else { return true }
		return !model.windowController.keepsApplicationAliveWithoutWindows
	}

	func applicationShouldHandleReopen(
		_ sender: NSApplication, hasVisibleWindows flag: Bool
	) -> Bool {
		if !flag {
			showMainWindow()
		}
		return true
	}

	func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
		let menu = NSMenu()
		menu.autoenablesItems = false
		if let model {
			let installedRegions = model.arknights.installation.installedRegions
			for region in installedRegions {
				let item = NSMenuItem(
					title: "Play \(region.displayName)",
					action: #selector(playRegion(_:)),
					keyEquivalent: ""
				)
				item.target = self
				item.representedObject = region.rawValue
				item.isEnabled = model.actions.canRequestDockLaunch
				menu.addItem(item)
			}
			if !installedRegions.isEmpty {
				menu.addItem(.separator())
			}
		}

		let screenshotItem = NSMenuItem(
			title: "Take Screenshot",
			action: #selector(takeScreenshot),
			keyEquivalent: ""
		)
		screenshotItem.target = self
		screenshotItem.isEnabled = model?.screenshots.canTakeScreenshot == true
		menu.addItem(screenshotItem)
		menu.addItem(.separator())

		let settingsItem = NSMenuItem(
			title: "Settings…",
			action: #selector(showSettings),
			keyEquivalent: ","
		)
		settingsItem.keyEquivalentModifierMask = [.command]
		settingsItem.target = self
		settingsItem.isEnabled = model != nil || openSettings != nil
		menu.addItem(settingsItem)
		let reportItem = NSMenuItem(
			title: "Report a Problem…",
			action: #selector(reportProblem),
			keyEquivalent: ""
		)
		reportItem.target = self
		menu.addItem(reportItem)
		return menu
	}

	@objc private func playRegion(_ sender: NSMenuItem) {
		guard
			let rawValue = sender.representedObject as? String,
			let region = GameRegion(rawValue: rawValue)
		else {
			showMainWindow()
			return
		}
		notifications.launch(region)
	}

	@objc private func takeScreenshot() {
		model?.screenshots.takeScreenshot()
	}

	@objc private func reportProblem() {
		model?.openProblemReport(source: .dock)
	}

	@objc private func showSettings() {
		openLauncherSettings()
	}

	func openLauncherSettings() {
		if let model {
			model.windowController.revealLauncher(openSettings: true)
			if model.windowController.isMainWindowVisible {
				bringExistingMainWindowToFront()
			}
			return
		}
		showMainWindow()
		openSettings?()
	}

	func showMainWindow() {
		model?.windowController.revealLauncher()
		bringExistingMainWindowToFront()
	}

	private func bringExistingMainWindowToFront() {
		guard let app = NSApp else { return }
		app.activate(ignoringOtherApps: true)
		let window =
			app.mainWindow ?? app.keyWindow
			?? app.windows.first(where: \.canBecomeMain)
		window?.deminiaturize(nil)
		window?.makeKeyAndOrderFront(nil)
	}
}
