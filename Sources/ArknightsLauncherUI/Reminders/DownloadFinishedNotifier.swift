// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation
import Observation

/// Posts a "download finished" notification when the user opted in and is not looking at the
/// launcher. It asks for permission only when the user turns the setting on.
@MainActor
@Observable
final class DownloadFinishedNotifier {
	/// `true` after macOS refused notifications for this app. Settings shows how to allow them.
	private(set) var isAccessDenied = false

	private let scheduler: any NotificationScheduling
	private let settings: LauncherPreferencesController
	private let isLauncherFrontmost: () -> Bool
	private let log: LauncherLog?

	init(
		scheduler: any NotificationScheduling,
		settings: LauncherPreferencesController,
		isLauncherFrontmost: @escaping () -> Bool,
		log: LauncherLog? = nil
	) {
		self.scheduler = scheduler
		self.settings = settings
		self.isLauncherFrontmost = isLauncherFrontmost
		self.log = log
	}

	/// Call when the preference changed. Turning it on asks for permission, and a refusal turns
	/// it back off so the toggle never promises a notification that cannot arrive.
	func preferenceDidChange() async {
		guard settings.notifiesWhenDownloadFinishes else { return }
		var authorization = await scheduler.authorization()
		if authorization == .notDetermined {
			do {
				authorization = try await scheduler.requestAuthorization() ? .authorized : .denied
			} catch {
				log?.warning(.settings, "notification-authorization-failed", error: error)
				return
			}
		}
		isAccessDenied = authorization == .denied
		if isAccessDenied { settings.notifiesWhenDownloadFinishes = false }
	}

	/// Call when a download for `region` finished.
	func downloadDidFinish(region: GameRegion) async {
		guard settings.notifiesWhenDownloadFinishes, !isLauncherFrontmost() else { return }
		guard await scheduler.authorization() == .authorized else { return }
		do {
			try await scheduler.add(
				LocalNotification(
					identifier: "download.finished.\(region.rawValue)",
					title: String(localized: "Download finished"),
					body: String(
						localized: "Arknights for \(region.displayName) is ready to play."),
					trigger: .immediate))
		} catch {
			log?.warning(
				.install, "notification-failed", ["server": region.rawValue], error: error)
		}
	}
}
