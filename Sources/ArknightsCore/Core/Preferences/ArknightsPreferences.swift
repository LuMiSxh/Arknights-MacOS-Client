// SPDX-License-Identifier: MPL-2.0

import Foundation
import Observation

/// The preferences that only apply to Arknights. `LauncherPreferencesController` owns it and
/// shares its write path, so a reset or reload covers these keys too.
@MainActor
@Observable
package final class ArknightsPreferences {
	private typealias Key = LauncherPreferencesStore.Key
	@ObservationIgnored private let writer: PreferenceWriter
	private var store: LauncherPreferencesStore { writer.store }

	package var launchOptions: GameLaunchOptions = .default {
		didSet {
			writer.persist(
				Key.gameLaunchOptions, from: Self.launchOptionsSummary(oldValue),
				to: Self.launchOptionsSummary(launchOptions)
			) {
				do {
					try store.setLaunchOptions(launchOptions)
				} catch {
					writer.log?.warning(.settings, "launch-options-save-failed", error: error)
				}
			}
		}
	}
	package var hasSavedLaunchOptions: Bool {
		store.defaults.data(forKey: Key.gameLaunchOptions) != nil
	}
	package var showsServerResetCountdown = Key.showsServerResetCountdown.defaultValue {
		didSet {
			writer.persist(
				showsServerResetCountdown, from: oldValue, for: Key.showsServerResetCountdown)
		}
	}
	package var resetReminderRegions: [GameRegion] = [] {
		didSet {
			writer.persist(
				Key.resetReminderRegions, from: Self.listSummary(oldValue),
				to: Self.listSummary(resetReminderRegions)
			) {
				store.setResetReminderRegions(resetReminderRegions)
				onResetReminderChanged?()
			}
		}
	}
	/// False until a server selection was saved, even an empty one.
	package var hasStoredResetReminderRegions: Bool { store.hasResetReminderRegions() }
	package var usesHardwareCursor = Key.usesHardwareCursor.defaultValue {
		didSet { writer.persist(usesHardwareCursor, from: oldValue, for: Key.usesHardwareCursor) }
	}
	package var dismissedInGameResolutionNote = Key.dismissedInGameResolutionNote.defaultValue {
		didSet {
			writer.persist(
				dismissedInGameResolutionNote, from: oldValue,
				for: Key.dismissedInGameResolutionNote)
		}
	}
	package var batterySaverEnabled = Key.batterySaverEnabled.defaultValue {
		didSet {
			writer.persist(batterySaverEnabled, from: oldValue, for: Key.batterySaverEnabled)
		}
	}
	/// The runtime patches the user turned off. Each is stored as its own switch.
	package var disabledRuntimePatches: Set<RuntimePatch> = [] {
		didSet {
			writer.persist {
				for patch in oldValue.symmetricDifference(disabledRuntimePatches) {
					writer.logChange(
						Key.runtimePatchEnabled(patch).name,
						from: !oldValue.contains(patch),
						to: !disabledRuntimePatches.contains(patch))
					store.set(
						!disabledRuntimePatches.contains(patch), for: Key.runtimePatchEnabled(patch)
					)
				}
			}
		}
	}
	package var batterySaverFrameRateLimit: GameFrameRateLimit = .fps30 {
		didSet {
			writer.persist(
				Key.batterySaverFrameRateLimit, from: oldValue.rawValue,
				to: batterySaverFrameRateLimit.rawValue
			) {
				store.setBatterySaverFrameRateLimit(batterySaverFrameRateLimit)
			}
		}
	}

	@ObservationIgnored package var onResetReminderChanged: (() -> Void)?

	init(writer: PreferenceWriter) {
		self.writer = writer
	}

	/// Reads every Arknights preference from the store. The controller calls it for its own
	/// `init` and `resetToDefaults`.
	func reload() {
		launchOptions = store.launchOptions(log: writer.log)
		showsServerResetCountdown = store.value(Key.showsServerResetCountdown)
		usesHardwareCursor = store.value(Key.usesHardwareCursor)
		dismissedInGameResolutionNote = store.value(Key.dismissedInGameResolutionNote)
		batterySaverEnabled = store.value(Key.batterySaverEnabled)
		disabledRuntimePatches = Set(
			RuntimePatch.allCases.filter { !store.value(Key.runtimePatchEnabled($0)) })
		batterySaverFrameRateLimit = store.batterySaverFrameRateLimit()
		resetReminderRegions = store.resetReminderRegions()
	}

	/// A stable summary without the target display's name or UUID, which identify the hardware.
	private static func launchOptionsSummary(_ options: GameLaunchOptions) -> String {
		[
			"displayMode=\(options.displayMode.rawValue)",
			"resolution=\(options.resolution.storageValue)",
			"fullscreenResolution=\(options.fullscreenResolution.storageValue)",
			"windowSize=\(options.windowSize.storageValue)",
			"usesGameSettings=\(options.usesGameSettings)",
			"renderingMode=\(options.renderingMode.rawValue)",
			"metalPerformanceHUD=\(options.usesMetalPerformanceHUD)",
			"gameMode=\(options.usesGameMode)",
			"synchronization=\(options.synchronizationMode.rawValue)",
			"frameRateLimit=\(options.frameRateLimit.rawValue)",
			"display=\(options.display == nil ? "primary" : "set")",
		].joined(separator: ",")
	}

	private static func listSummary<Element: RawRepresentable>(
		_ values: some Sequence<Element>
	) -> String where Element.RawValue == String {
		let names = values.map(\.rawValue).sorted()
		return names.isEmpty ? "none" : names.joined(separator: ",")
	}
}
