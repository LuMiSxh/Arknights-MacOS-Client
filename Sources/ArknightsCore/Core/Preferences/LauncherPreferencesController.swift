// SPDX-License-Identifier: MPL-2.0

import Foundation
import Observation

@MainActor
@Observable
package final class LauncherPreferencesController {
	private let log: LauncherLog?
	package var automaticallyChecksLauncherUpdates = Key.automaticLauncherUpdates.defaultValue {
		didSet {
			writer.persist(
				automaticallyChecksLauncherUpdates, from: oldValue,
				for: Key.automaticLauncherUpdates
			) {
				if !isReloading, automaticallyChecksLauncherUpdates {
					onLauncherUpdateCheckRequested?()
				}
			}
		}
	}
	package var automaticallyChecksGameUpdates = Key.automaticGameUpdates.defaultValue {
		didSet {
			writer.persist(
				automaticallyChecksGameUpdates, from: oldValue, for: Key.automaticGameUpdates
			) {
				if !isReloading, automaticallyChecksGameUpdates {
					onGameUpdateCheckRequested?()
				}
			}
		}
	}
	package var announcementsEnabled = Key.announcementsEnabled.defaultValue {
		didSet {
			writer.persist(announcementsEnabled, from: oldValue, for: Key.announcementsEnabled) {
				if !isReloading, announcementsEnabled { onAnnouncementCheckRequested?() }
			}
		}
	}
	package var showsGameVersion = Key.showsGameVersion.defaultValue {
		didSet { writer.persist(showsGameVersion, from: oldValue, for: Key.showsGameVersion) }
	}
	package var showsBranding = Key.showsBranding.defaultValue {
		didSet { writer.persist(showsBranding, from: oldValue, for: Key.showsBranding) }
	}
	package var playsLauncherMusic = Key.playsLauncherMusic.defaultValue {
		didSet { writer.persist(playsLauncherMusic, from: oldValue, for: Key.playsLauncherMusic) }
	}
	package var launcherMusicURL = Key.launcherMusicURL.defaultValue {
		didSet { writer.persist(launcherMusicURL, from: oldValue, for: Key.launcherMusicURL) }
	}
	package var showsPlayingMusic = Key.showsPlayingMusic.defaultValue {
		didSet { writer.persist(showsPlayingMusic, from: oldValue, for: Key.showsPlayingMusic) }
	}
	package var showsDiscordPresence = Key.showsDiscordPresence.defaultValue {
		didSet {
			writer.persist(showsDiscordPresence, from: oldValue, for: Key.showsDiscordPresence) {
				onDiscordPresenceChanged?()
			}
		}
	}
	package var launcherMusicVolume = Key.launcherMusicVolume.defaultValue {
		didSet { writer.persist(launcherMusicVolume, from: oldValue, for: Key.launcherMusicVolume) }
	}
	package var launcherMusicMuted = Key.launcherMusicMuted.defaultValue {
		didSet { writer.persist(launcherMusicMuted, from: oldValue, for: Key.launcherMusicMuted) }
	}
	package var usesDynamicTheme = Key.usesDynamicTheme.defaultValue {
		didSet {
			writer.persist(usesDynamicTheme, from: oldValue, for: Key.usesDynamicTheme) {
				onDynamicThemeChanged?()
			}
		}
	}
	package var launcherAppearance: LauncherAppearance = .system {
		didSet {
			writer.persist(
				Key.launcherAppearance, from: oldValue.rawValue, to: launcherAppearance.rawValue
			) {
				store.setLauncherAppearance(launcherAppearance)
			}
		}
	}
	package var updateChannel: UpdateChannel = .stable {
		didSet {
			writer.persist(
				Key.updateChannel, from: oldValue.rawValue, to: updateChannel.rawValue
			) {
				store.setUpdateChannel(updateChannel)
			}
		}
	}
	package var afterLaunchBehavior: LauncherAfterLaunchBehavior = .keepOpen {
		didSet {
			writer.persist(
				Key.afterLaunchBehavior, from: oldValue.rawValue, to: afterLaunchBehavior.rawValue
			) {
				store.setAfterLaunchBehavior(afterLaunchBehavior)
			}
		}
	}
	package var skipsLauncherOnStartup = Key.skipsLauncherOnStartup.defaultValue {
		didSet {
			writer.persist(
				skipsLauncherOnStartup, from: oldValue, for: Key.skipsLauncherOnStartup)
		}
	}
	package var notifiesWhenDownloadFinishes = Key.notifiesWhenDownloadFinishes.defaultValue {
		didSet {
			writer.persist(
				notifiesWhenDownloadFinishes, from: oldValue, for: Key.notifiesWhenDownloadFinishes
			) {
				onDownloadNotificationChanged?()
			}
		}
	}
	package var homeTheme: HomeTheme = .automatic {
		didSet {
			writer.persist(Key.homeTheme, from: oldValue.rawValue, to: homeTheme.rawValue) {
				store.setHomeTheme(homeTheme)
			}
		}
	}
	package var brandingTheme: HomeTheme = .automatic {
		didSet {
			writer.persist(Key.brandingTheme, from: oldValue.rawValue, to: brandingTheme.rawValue) {
				store.setBrandingTheme(brandingTheme)
			}
		}
	}

	package var resetReminderTiming: ResetReminderTiming = .off {
		didSet {
			writer.persist(
				Key.resetReminderTiming, from: oldValue.rawValue, to: resetReminderTiming.rawValue
			) {
				store.setResetReminderTiming(resetReminderTiming)
				onResetReminderChanged?()
			}
		}
	}

	package var debugLoggingEnabled = Key.debugLoggingEnabled.defaultValue {
		didSet {
			writer.persist(debugLoggingEnabled, from: oldValue, for: Key.debugLoggingEnabled) {
				onDebugLoggingChanged?(debugLoggingEnabled)
			}
		}
	}
	package var screenshotShortcut: ScreenshotShortcut = .off {
		didSet {
			writer.persist(
				Key.screenshotShortcut, from: Self.shortcutKind(oldValue),
				to: Self.shortcutKind(screenshotShortcut)
			) {
				store.setScreenshotShortcut(screenshotShortcut)
				onScreenshotShortcutChanged?(oldValue)
			}
		}
	}
	package var screenshotNotifies = Key.screenshotNotifies.defaultValue {
		didSet { writer.persist(screenshotNotifies, from: oldValue, for: Key.screenshotNotifies) }
	}
	/// The folder the user chose for screenshots, or `nil` for the default folder.
	/// The folder the user chose for screenshots, or `nil` for the default folder.
	package var screenshotDirectory: URL? {
		didSet {
			writer.persist(
				Key.screenshotDirectory, from: oldValue, to: screenshotDirectory, isPrivate: true
			) {
				store.setScreenshotDirectory(screenshotDirectory)
			}
		}
	}

	@ObservationIgnored package var onLauncherUpdateCheckRequested: (() -> Void)?
	@ObservationIgnored package var onGameUpdateCheckRequested: (() -> Void)?
	@ObservationIgnored package var onAnnouncementCheckRequested: (() -> Void)?
	@ObservationIgnored package var onDynamicThemeChanged: (() -> Void)?

	@ObservationIgnored package var onDiscordPresenceChanged: (() -> Void)?
	@ObservationIgnored package var onDownloadNotificationChanged: (() -> Void)?
	/// Called with the new value after the user turns debug logging on or off.
	@ObservationIgnored package var onDebugLoggingChanged: ((Bool) -> Void)?
	@ObservationIgnored package var onResetReminderChanged: (() -> Void)?
	/// Called with the previous value after the shortcut changes, including a reset to defaults.
	@ObservationIgnored package var onScreenshotShortcutChanged: ((ScreenshotShortcut) -> Void)?

	private typealias Key = LauncherPreferencesStore.Key
	private var store: LauncherPreferencesStore { writer.store }
	@ObservationIgnored private let writer: PreferenceWriter
	/// The Arknights-only preferences. They share this controller's reload and reset.
	@ObservationIgnored package let arknights: ArknightsPreferences
	private var isReloading: Bool { writer.isReloading }

	package init(store: LauncherPreferencesStore, log: LauncherLog? = nil) {
		let writer = PreferenceWriter(store: store, log: log)
		self.writer = writer
		self.log = log
		arknights = ArknightsPreferences(writer: writer)
		reload()
		writer.isLoaded = true
	}

	/// Keeps region and installation locations intact because they point to user files.
	/// Keeps region and installation locations intact because they point to user files.
	package func resetToDefaults(canModifyLaunchOptions: Bool) -> Bool {
		guard canModifyLaunchOptions else { return false }
		writer.isReloading = true
		store.removeResettablePreferences()
		reload()
		writer.isReloading = false
		log?.info(.settings, "reset-to-defaults")
		return true
	}

	/// Reads every preference from the store. `init` and `resetToDefaults` share it, so the
	/// two cannot drift apart.
	private func reload() {
		automaticallyChecksLauncherUpdates = store.value(Key.automaticLauncherUpdates)
		automaticallyChecksGameUpdates = store.value(Key.automaticGameUpdates)
		announcementsEnabled = store.value(Key.announcementsEnabled)
		showsGameVersion = store.value(Key.showsGameVersion)
		showsBranding = store.value(Key.showsBranding)
		playsLauncherMusic = store.value(Key.playsLauncherMusic)
		launcherMusicURL = store.value(Key.launcherMusicURL)
		showsPlayingMusic = store.value(Key.showsPlayingMusic)
		showsDiscordPresence = store.value(Key.showsDiscordPresence)
		launcherMusicVolume = store.value(Key.launcherMusicVolume)
		launcherMusicMuted = store.value(Key.launcherMusicMuted)
		usesDynamicTheme = store.value(Key.usesDynamicTheme)
		debugLoggingEnabled = store.value(Key.debugLoggingEnabled)
		screenshotShortcut = store.screenshotShortcut()
		screenshotNotifies = store.value(Key.screenshotNotifies)
		screenshotDirectory = store.screenshotDirectory()
		launcherAppearance = store.launcherAppearance()
		updateChannel = store.updateChannel()
		afterLaunchBehavior = store.afterLaunchBehavior()
		skipsLauncherOnStartup = store.value(Key.skipsLauncherOnStartup)
		notifiesWhenDownloadFinishes = store.value(Key.notifiesWhenDownloadFinishes)
		homeTheme = store.homeTheme()
		brandingTheme = store.brandingTheme()
		resetReminderTiming = store.resetReminderTiming()
		arknights.reload()
	}

	/// The shortcut kind only; a custom shortcut's label is user text.
	private static func shortcutKind(_ shortcut: ScreenshotShortcut) -> String {
		switch shortcut {
		case .off: "off"
		case .standard: "standard"
		case .custom: "custom"
		}
	}
}
