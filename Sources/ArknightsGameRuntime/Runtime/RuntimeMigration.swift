// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameInstallation
import ArknightsInfrastructure
import Foundation

// One-time Wine prefix setup step, recorded so it isn't replayed on every launch.
enum RuntimeMigration: String, CaseIterable, Codable, Sendable, LogValue {
	case initializeWinePrefix = "initialize-wine-prefix"
	case installDXMT = "install-dxmt"
	case configureRegistry = "configure-registry"
	/// Appended last so prefixes migrated by earlier builds replay only this step.
	case shareRuntimeLibraries = "share-runtime-libraries"
}

package struct RuntimeMigrationState: Codable, Equatable, Sendable {
	static let currentSchemaVersion = 1

	let schemaVersion: Int
	let runtimeRevision: String
	private(set) var completed: [RuntimeMigration]

	init(
		runtimeRevision: String,
		completed: [RuntimeMigration] = []
	) {
		schemaVersion = Self.currentSchemaVersion
		self.runtimeRevision = runtimeRevision
		self.completed = completed
	}

	private enum CodingKeys: String, CodingKey {
		case schemaVersion, runtimeRevision, completed
	}

	/// Skips step names this build no longer knows. 1.0.x recorded `remove-legacy-32-bit-libraries`,
	/// a step since retired, and a prefix state that holds it must still load.
	package init(from decoder: any Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
		runtimeRevision = try container.decode(String.self, forKey: .runtimeRevision)
		completed = try container.decode([String].self, forKey: .completed)
			.compactMap(RuntimeMigration.init(rawValue:))
	}

	func contains(_ migration: RuntimeMigration) -> Bool {
		completed.contains(migration)
	}

	mutating func complete(_ migration: RuntimeMigration) {
		guard !contains(migration) else { return }
		completed.append(migration)
	}
}

// Decides which migrations still need to run: a schema or runtime-revision mismatch, a
// missing system registry, or an explicitly invalidated step all restart from that point
// forward, rather than replaying every step unconditionally.
struct RuntimeMigrationPlan: Sendable {
	private(set) var state: RuntimeMigrationState
	let pending: [RuntimeMigration]

	init(
		expectedRevision: String,
		installedState: RuntimeMigrationState?,
		hasSystemRegistry: Bool,
		invalidatedMigrations: Set<RuntimeMigration> = []
	) {
		let canResume =
			hasSystemRegistry
			&& installedState?.schemaVersion == RuntimeMigrationState.currentSchemaVersion
			&& installedState?.runtimeRevision == expectedRevision
		let resolvedState =
			canResume
			? installedState ?? RuntimeMigrationState(runtimeRevision: expectedRevision)
			: RuntimeMigrationState(runtimeRevision: expectedRevision)
		state = resolvedState
		let firstPendingIndex = RuntimeMigration.allCases.firstIndex {
			!resolvedState.contains($0) || invalidatedMigrations.contains($0)
		}
		pending =
			firstPendingIndex.map {
				Array(RuntimeMigration.allCases[$0...])
			} ?? []
	}

	mutating func complete(_ migration: RuntimeMigration) {
		state.complete(migration)
	}
}

// Wine's `wineboot` rewrites a prefix whose `.update-timestamp` differs from the mtime of the
// runtime's `wine.inf`. A rebuilt runtime changes that mtime, so the prefix needs the same
// update that `initializePrefix` replays with the Mac driver disabled.
enum WinePrefixUpdateStamp {
	static let fileName = ".update-timestamp"
	static let wineInfRelativePath = "share/wine/wine.inf"
	// Wine skips the update when the stamp file starts with this text.
	private static let disabledMarker = "disable"

	/// `contents` is nil when the stamp file is missing. Parses like wineboot's `strtoul`:
	/// leading ASCII digits, or 0 when there are none.
	static func isStale(contents: String?, wineInfModificationTime: Int) -> Bool {
		guard let contents else { return true }
		if contents.hasPrefix(disabledMarker) { return false }
		let recorded = Int(contents.prefix { $0.isASCII && $0.isNumber }) ?? 0
		return recorded != wineInfModificationTime
	}
}

// Reads and writes `RuntimeMigrationState` inside the Wine prefix.
struct RuntimeMigrationStore {
	static let stateFileName = ".arknights-runtime-migrations.json"

	private static let stateStore = JSONFileStore(
		maximumBytes: AppConstants.Game.runtimeMigrationStateMaximumBytes
	)

	private let fileManager: FileManager

	init(fileManager: FileManager = .default) {
		self.fileManager = fileManager
	}

	func load(from prefixDirectory: URL) throws -> RuntimeMigrationState? {
		try Self.stateStore.read(
			RuntimeMigrationState.self,
			at: prefixDirectory.appending(path: Self.stateFileName)
		)
	}

	func save(_ state: RuntimeMigrationState, to prefixDirectory: URL) throws {
		try Self.stateStore.write(state, to: prefixDirectory.appending(path: Self.stateFileName))
	}

	// Touches only setup bookkeeping, never game files or Wine's own
	// user directories (saves, cookies, Documents).
	func reset(prefixDirectory: URL) throws {
		let stateURL = prefixDirectory.appending(path: Self.stateFileName)
		try removeIfPresent(at: stateURL)
	}

	private func removeIfPresent(at url: URL) throws {
		do {
			try fileManager.removeItem(at: url)
		} catch let error where GameShimIO.isMissingFile(error) {
			return
		}
	}
}
