// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsCustomization
import ArknightsGameInstallation
import ArknightsGameRuntime
import ArknightsPresence

extension LauncherViewModel {
	/// Wires the callback channels between the controllers. Kept out of `init` so the
	/// construction order stays readable.
	func wireCallbacks() {
		arknights.storage.onStorageOverviewChanged = { [weak self] in
			self?.storageOverview.refreshNow()
		}
		let resetReminderChanged: () -> Void = { [weak self] in
			self?.reminders.preferencesDidChange()
		}
		settings.onResetReminderChanged = resetReminderChanged
		settings.arknights.onResetReminderChanged = resetReminderChanged
		settings.onDownloadNotificationChanged = { [weak self] in
			guard let notifier = self?.downloadNotifier else { return }
			Task { await notifier.preferenceDidChange() }
		}
		arknights.installation.onDownloadFinished = { [weak self] region in
			guard let notifier = self?.downloadNotifier else { return }
			Task { await notifier.downloadDidFinish(region: region) }
		}
		arknights.installation.onInstalledRegionsChanged = { [weak self] in
			self?.reminders.installedRegionsDidChange()
		}
		settings.onLauncherUpdateCheckRequested = { [weak self] in
			self?.actions.checkLauncherUpdates()
		}
		settings.onGameUpdateCheckRequested = { [weak self] in
			self?.actions.checkGameUpdates()
		}
		settings.onAnnouncementCheckRequested = { [weak self] in
			self?.actions.checkAnnouncements()
		}
		settings.onDebugLoggingChanged = { [weak self] enabled in
			self?.log.setDebugEnabled(enabled)
		}
		settings.onDynamicThemeChanged = { [weak self] in
			self?.customization.updateThemeColor()
		}

		settings.onDiscordPresenceChanged = { [weak self] in
			self?.discordPresence.activityDidChange()
		}

		_ = lifecycle.observeActivityChanges { [weak self] in
			self?.discordPresence.activityDidChange()
		}
		arknights.installation.onMetadataRefreshCancellationRequested = { [weak self] in
			self?.refreshController.cancelForInstallationStart()
		}
		runtimeSelection.onRuntimeInstalled = { [weak self] in
			self?.environmentRefresh.requestRefresh()
		}
		arknights.gameSession.onInstalledRuntimeChanged = { [weak self] details in
			self?.runtimeSelection.installedRuntime = details
		}
		arknights.gameSession.onGameSessionEnded = { [weak self] outcome in
			self?.windowController.gameSessionDidEnd(outcome)
		}
		arknights.gameSession.yieldMaintenanceToLaunch = { [weak self] in
			await self?.environmentRefresh.cancelAndWait()
		}
		arknights.installation.onLaunchRequested = { [weak self] in
			self?.arknights.gameSession.launch()
		}
		arknights.gameSession.customGameIconURL = { [weak self] in
			guard let self else { return nil }
			return customization.hasCustomGameIcon ? paths.customGameIcon : nil
		}
		arknights.gameSession.applyLoaderIcon = { bundle in
			let iconData = try BundledResource.appIcon.data()
			guard let icon = NSImage(data: iconData) else {
				throw LoaderIconError.missingAppIcon
			}
			guard NSWorkspace.shared.setIcon(icon, forFile: bundle.path, options: []) else {
				throw LoaderIconError.setIconFailed
			}
		}
		discordPresence.activityDidChange()
	}

	private enum LoaderIconError: Error {
		case missingAppIcon
		case setIconFailed
	}

}
