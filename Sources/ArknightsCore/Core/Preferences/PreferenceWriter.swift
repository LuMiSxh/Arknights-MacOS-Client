// SPDX-License-Identifier: MPL-2.0

import Foundation

/// The write path every preference group shares: it gates writes until the first load,
/// silences reloads, and logs each user-made change once.
@MainActor
final class PreferenceWriter {
	let store: LauncherPreferencesStore
	let log: LauncherLog?
	// The controller loads without writing defaults back; later changes persist.
	var isLoaded = false
	// True while `resetToDefaults` reloads, so a default value does not start a network check.
	var isReloading = false

	init(store: LauncherPreferencesStore, log: LauncherLog?) {
		self.store = store
		self.log = log
	}

	func persist<Value: Sendable & LogValue>(
		_ value: Value, from old: Value, for key: LauncherPreferencesStore.ScalarKey<Value>,
		then effect: () -> Void = {}
	) {
		persist {
			logChange(
				key.name, from: old, to: value,
				isPrivate: Self.privateKeys.contains(key.name))
			store.set(value, for: key)
			effect()
		}
	}

	/// Persists one setting and logs the user-made change as `from`/`to`.
	func persist(
		_ key: String, from old: any LogValue, to new: any LogValue,
		isPrivate: Bool = false, _ write: () -> Void
	) {
		persist {
			logChange(key, from: old, to: new, isPrivate: isPrivate)
			write()
		}
	}

	/// Runs a preference write only after the first load has finished. Reloading then
	/// never writes defaults back or fires change handlers.
	func persist(_ write: () -> Void) {
		guard isLoaded else { return }
		write()
	}

	/// Logs each user-made change once. Init and reset reloads stay silent; a reset logs one
	/// `reset-to-defaults` line instead.
	func logChange(
		_ key: String, from old: any LogValue, to new: any LogValue, isPrivate: Bool = false
	) {
		guard !isReloading else { return }
		let oldText = old.logValue
		let newText = new.logValue
		guard oldText != newText else { return }
		log?.info(
			.settings, "changed",
			[
				"key": key,
				"from": isPrivate ? "<set>" : oldText,
				"to": isPrivate ? "<set>" : newText,
			])
	}

	/// Paths and URLs that identify the user or their files log as set, never as values.
	private static let privateKeys: Set<String> = [
		LauncherPreferencesStore.Key.launcherMusicURL.name,
		LauncherPreferencesStore.Key.screenshotDirectory,
	]
}
