// SPDX-License-Identifier: MPL-2.0

import Foundation

// Key names live in `LauncherPreferencesStore.Key`; a step names a retired key as a literal.
struct PreferencesMigrationStore {
	let defaults: UserDefaults

	func remove(_ key: String) {
		defaults.removeObject(forKey: key)
	}

	func removeKeys(withPrefix prefix: String, keeping: String? = nil) {
		for key in defaults.dictionaryRepresentation().keys
		where key.hasPrefix(prefix) && !(keeping.map(key.hasPrefix) ?? false) {
			defaults.removeObject(forKey: key)
		}
	}
}

/// Runs each pending preferences migration once, in version order, and records the last version.
/// Steps must be idempotent. A fresh install runs them on empty defaults.
/// Wine prefix changes belong to `RuntimeMigration`.
package struct PreferencesMigrator {
	struct Step: Sendable {
		let version: Int
		let run: @Sendable (PreferencesMigrationStore) -> Void
	}

	// Append a step with the next version. Never edit or reorder a released step.
	static let steps: [Step] = [
		// Accents cached by the pre-v2 algorithm.
		Step(version: 1) {
			$0.removeKeys(withPrefix: "dynamicThemeAccent.", keeping: "dynamicThemeAccent.v2.")
		},
		// Retired: converted launch options stored before 0.7.0. The marker keeps version 2 recorded.
		Step(version: 2) { _ in },
		// 0.8 development builds cached theme values in preferences and offered a hidden Retina
		// override. Theme values now live in `AppPaths.themeCache`; Rendering covers Retina.
		Step(version: 3) {
			$0.removeKeys(withPrefix: "dynamicThemeAccent")
			$0.remove("homeLuminanceCache")
			$0.remove("forceDisableRetina")
		},
		// The developer-only Canary Features toggle was written but never read.
		Step(version: 4) { $0.remove("canaryFeaturesEnabled") },
	]

	private static let versionKey = LauncherPreferencesStore.Key.preferencesMigrationVersion

	let steps: [Step]

	package init() {
		self.init(steps: Self.steps)
	}

	init(steps: [Step]) {
		self.steps = steps
	}

	package func migrate(_ defaults: UserDefaults) {
		let applied = defaults.integer(forKey: Self.versionKey)
		let store = PreferencesMigrationStore(defaults: defaults)
		for step in steps where step.version > applied {
			step.run(store)
			defaults.set(step.version, forKey: Self.versionKey)
		}
	}
}
