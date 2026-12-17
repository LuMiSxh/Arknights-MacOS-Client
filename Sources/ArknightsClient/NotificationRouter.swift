// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsLauncherUI
@preconcurrency import UserNotifications

/// Handles notification actions and Dock launches, buffering a launch requested before the
/// scene created the model.
@MainActor
final class NotificationRouter: NSObject {
	weak var model: LauncherViewModel? {
		didSet { launchPendingRegion() }
	}
	var showMainWindow: () -> Void = {}
	/// A launch requested from a notification before the scene created the model (cold start).
	private var pendingLaunchRegion: GameRegion?

	// `UNUserNotificationCenter.current()` traps outside an app bundle, as in `swift run`.
	func installNotificationDelegate() {
		guard Bundle.main.bundleURL.pathExtension == "app" else { return }
		UNUserNotificationCenter.current().delegate = self
	}

	/// Launches through the Dock guards and shows the window when the launch is refused.
	func launch(_ region: GameRegion) {
		guard let model else {
			pendingLaunchRegion = region
			showMainWindow()
			return
		}
		Task {
			if !(await model.actions.launchFromDock(region: region)) {
				showMainWindow()
			}
		}
	}

	private func launchPendingRegion() {
		guard model != nil, let region = pendingLaunchRegion else { return }
		pendingLaunchRegion = nil
		launch(region)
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
			// A tap or the Show in Finder button both reveal the file. Neither needs the launcher.
			if let path = content.userInfo[AppConstants.Screenshots.pathUserInfoKey] as? String {
				await MainActor.run {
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
