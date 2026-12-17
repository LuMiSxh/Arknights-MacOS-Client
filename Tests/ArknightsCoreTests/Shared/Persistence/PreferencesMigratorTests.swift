// SPDX-License-Identifier: MPL-2.0

import ArknightsTestSupport
import Foundation
import Synchronization
import Testing

@testable import ArknightsCore

@MainActor
struct PreferencesMigratorTests {
	@Test
	func pendingStepsRunOnceInOrderAndRecordTheVersion() {
		let (defaults, suiteName) = makeIsolatedDefaults("PreferencesMigratorTests")
		defer { defaults.removePersistentDomain(forName: suiteName) }
		let ran = Mutex<[Int]>([])
		let migrator = PreferencesMigrator(steps: [
			.init(version: 1) { _ in ran.withLock { $0.append(1) } },
			.init(version: 2) { _ in ran.withLock { $0.append(2) } },
			.init(version: 3) { _ in ran.withLock { $0.append(3) } },
		])
		defaults.set(1, forKey: LauncherPreferencesStore.Key.preferencesMigrationVersion)

		migrator.migrate(defaults)
		migrator.migrate(defaults)

		#expect(ran.withLock { $0 } == [2, 3])
		#expect(
			defaults.integer(forKey: LauncherPreferencesStore.Key.preferencesMigrationVersion) == 3)
	}

	@Test
	func retiredKeysAreRemovedForAnOlderInstall() {
		let (defaults, suiteName) = makeIsolatedDefaults("PreferencesMigratorTests")
		defer { defaults.removePersistentDomain(forName: suiteName) }
		// 0.7.1 recorded version 2 and never ran the 0.8 development steps.
		defaults.set(2, forKey: LauncherPreferencesStore.Key.preferencesMigrationVersion)
		defaults.set(["hue": 0.1], forKey: "dynamicThemeAccent.v2.legacy-cache")
		defaults.set(["hue": 0.2], forKey: "dynamicThemeAccent.v4.current-cache")
		defaults.set([["identity": "old", "score": 0.5]], forKey: "homeLuminanceCache")
		defaults.set(true, forKey: "forceDisableRetina")
		defaults.set(true, forKey: "canaryFeaturesEnabled")

		PreferencesMigrator().migrate(defaults)

		#expect(defaults.object(forKey: "dynamicThemeAccent.v2.legacy-cache") == nil)
		#expect(defaults.object(forKey: "dynamicThemeAccent.v4.current-cache") == nil)
		#expect(defaults.object(forKey: "homeLuminanceCache") == nil)
		#expect(defaults.object(forKey: "forceDisableRetina") == nil)
		#expect(defaults.object(forKey: "canaryFeaturesEnabled") == nil)
		#expect(
			defaults.integer(forKey: LauncherPreferencesStore.Key.preferencesMigrationVersion) == 4)
	}

	@Test
	func stepsAreOrderedByIncreasingVersion() {
		let steps = PreferencesMigrator.steps
		#expect(zip(steps, steps.dropFirst()).allSatisfy { $0.version < $1.version })
	}
}
