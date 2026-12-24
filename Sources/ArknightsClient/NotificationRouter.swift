// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsLauncherUI
@preconcurrency import UserNotifications

/// Handles notification actions and Dock launches.
@MainActor
final class NotificationRouter: NSObject {
	weak var model: LauncherViewModel?
	var showMainWindow: () -> Void = {}

	// `UNUserNotificationCenter.current()` traps outside an app bundle, as in `swift run`.
	func installNotificationDelegate() {
		guard Bundle.main.bundleURL.pathExtension == "app" else { return }
		UNUserNotificationCenter.current().delegate = self
	}

	/// Launches through the Dock guards and shows the window when the launch is refused.
	func launch(_ region: GameRegion) {
		guard let model else {
			showMainWindow()
			return
		}
		Task {
			if !(await model.actions.launchFromDock(region: region)) {
				showMainWindow()
			}
		}
	}
}

extension NotificationRouter: UNUserNotificationCenterDelegate {
	// The system calls these off the main actor.
	nonisolated func userNotificationCenter(
		_ center: UNUserNotificationCenter,
		willPresent notification: UNNotification
	) async -> UNNotificationPresentationOptions {
		// The launcher is the foreground app when its reminder is due, so show it as a banner.
		[.banner, .sound]
	}

	nonisolated func userNotificationCenter(
		_ center: UNUserNotificationCenter,
		didReceive response: UNNotificationResponse
	) async {
		let content = response.notification.request.content
		if content.categoryIdentifier == AppConstants.Screenshots.notificationCategory {
			// A tap or the Show in Finder button both reveal the file. Neither opens the launcher
			// window or starts the game.
			let path = content.userInfo[AppConstants.Screenshots.pathUserInfoKey] as? String
			await MainActor.run {
				// Keeps a screenshot response that started the app from also starting the game.
				model?.windowController.cancelHeadlessAutoLaunch()
				if let path {
					NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: path)])
				}
			}
			return
		}
		let reminderRegion =
			content.categoryIdentifier == AppConstants.Reminders.notificationCategory
			? (content.userInfo[AppConstants.Reminders.regionUserInfoKey] as? String)
				.flatMap(GameRegion.init(rawValue:))
			: nil
		await MainActor.run {
			if let reminderRegion {
				launch(reminderRegion)
			} else {
				showMainWindow()
			}
		}
	}
}
