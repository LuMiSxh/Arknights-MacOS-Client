// SPDX-License-Identifier: MPL-2.0

import Foundation
import Observation

/// The preferences that only apply to Arknights: Endfield. `LauncherPreferencesController` owns it
/// and shares its write path, so a reset or reload covers these keys too.
@MainActor
@Observable
package final class EndfieldPreferences {
	private typealias Key = LauncherPreferencesStore.Key
	@ObservationIgnored private let writer: PreferenceWriter
	private var store: LauncherPreferencesStore { writer.store }

	package var usesMetalPerformanceHUD = Key.endfieldUsesMetalPerformanceHUD.defaultValue {
		didSet {
			writer.persist(
				usesMetalPerformanceHUD, from: oldValue, for: Key.endfieldUsesMetalPerformanceHUD)
		}
	}
	package var usesGameMode = Key.endfieldUsesGameMode.defaultValue {
		didSet {
			writer.persist(usesGameMode, from: oldValue, for: Key.endfieldUsesGameMode)
		}
	}
	package var retinaMode = Key.endfieldRetinaMode.defaultValue {
		didSet {
			writer.persist(retinaMode, from: oldValue, for: Key.endfieldRetinaMode)
		}
	}
	package var usesStepministrator = Key.endfieldUsesStepministrator.defaultValue {
		didSet {
			writer.persist(
				usesStepministrator, from: oldValue, for: Key.endfieldUsesStepministrator)
		}
	}
	package var launchesThroughOfficialStarter =
		Key.endfieldLaunchesThroughOfficialStarter.defaultValue
	{
		didSet {
			writer.persist(
				launchesThroughOfficialStarter, from: oldValue,
				for: Key.endfieldLaunchesThroughOfficialStarter)
		}
	}
	package var dismissedCanaryWarning = Key.endfieldDismissedCanaryWarning.defaultValue {
		didSet {
			writer.persist(
				dismissedCanaryWarning, from: oldValue, for: Key.endfieldDismissedCanaryWarning)
		}
	}
	package var resetReminderZones: [EndfieldResetZone] = [] {
		didSet {
			writer.persist(
				Key.endfieldResetReminderZones,
				from: oldValue.map(\.rawValue).joined(separator: ","),
				to: resetReminderZones.map(\.rawValue).joined(separator: ",")
			) {
				store.setEndfieldResetReminderZones(resetReminderZones)
				onResetReminderChanged?()
			}
		}
	}
	@ObservationIgnored package var onResetReminderChanged: (() -> Void)?
	/// The Endfield-applicable runtime patches the user turned off. Each is stored as its own switch.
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

	init(writer: PreferenceWriter) {
		self.writer = writer
	}

	/// Reads every Endfield preference from the store. `LauncherPreferencesController` calls it
	/// for `init` and `resetToDefaults`.
	func reload() {
		usesMetalPerformanceHUD = store.value(Key.endfieldUsesMetalPerformanceHUD)
		usesGameMode = store.value(Key.endfieldUsesGameMode)
		retinaMode = store.value(Key.endfieldRetinaMode)
		usesStepministrator = store.value(Key.endfieldUsesStepministrator)
		launchesThroughOfficialStarter = store.value(Key.endfieldLaunchesThroughOfficialStarter)
		dismissedCanaryWarning = store.value(Key.endfieldDismissedCanaryWarning)
		resetReminderZones = store.endfieldResetReminderZones()
		disabledRuntimePatches = Set(
			RuntimePatch.allCases.filter {
				$0.games.contains(.endfield) && !store.value(Key.runtimePatchEnabled($0))
			})
	}
}
