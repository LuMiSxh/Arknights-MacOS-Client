// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation

extension EndfieldInstaller {
	/// Resume state. It names the parts it was built for, so a changed manifest resets it.
	struct InstallState: Codable, Equatable {
		var parts: [EndfieldPartSignature]
		var completed: Set<Int> = []
		var deleted: Set<Int> = []
		var extracted: Set<Int> = []
	}

	struct CachedPlan: Codable {
		let parts: [EndfieldPartSignature]
		let directory: Zip64StreamReader.CentralDirectory
	}

	/// Returns the saved state when it belongs to `signature`; otherwise a fresh state. A reset
	/// is safe: parts not marked completed are re-verified by size and MD5 before reuse, and
	/// extraction overwrites its targets.
	func loadState(from url: URL, matching signature: [EndfieldPartSignature]) -> InstallState {
		let fresh = InstallState(parts: signature)
		guard FileManager.default.fileExists(atPath: url.path) else { return fresh }
		do {
			let data = try BoundedFileReader.readRegularFile(
				at: url, maximumBytes: AppConstants.Endfield.patchManifestMaximumBytes)
			let state = try JSONDecoder().decode(InstallState.self, from: data)
			guard state.parts == signature else {
				log?.info(.install, "endfield-state-reset")
				return fresh
			}
			return state
		} catch {
			log?.warning(.install, "endfield-state-invalid", error: error)
			return fresh
		}
	}

	func loadPlan(
		from url: URL,
		matching signature: [EndfieldPartSignature]
	) -> Zip64StreamReader.CentralDirectory? {
		guard FileManager.default.fileExists(atPath: url.path) else { return nil }
		do {
			let data = try BoundedFileReader.readRegularFile(
				at: url, maximumBytes: AppConstants.Endfield.centralDirectoryRangeBudgetBytes)
			let cached = try JSONDecoder().decode(CachedPlan.self, from: data)
			return cached.parts == signature ? cached.directory : nil
		} catch {
			log?.warning(.install, "endfield-plan-cache-invalid", error: error)
			return nil
		}
	}

	static func saveState(_ state: InstallState, to url: URL) throws {
		try writeJSON(state, to: url)
	}

	static func writeJSON<T: Encodable>(_ value: T, to url: URL) throws {
		try FileManager.default.createDirectory(
			at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
		let data = try JSONEncoder().encode(value)
		let tmp = url.deletingLastPathComponent().appending(path: url.lastPathComponent + ".tmp")
		try data.write(to: tmp, options: .atomic)
		guard rename(tmp.path, url.path) == 0 else {
			// best effort: remove temp JSON on rename failure
			try? FileManager.default.removeItem(at: tmp)
			throw POSIXError(.init(rawValue: errno) ?? .EIO)
		}
	}

	static func checkFreeDiskSpace(at directory: URL, requiredBytes: Int64) throws {
		try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
		let values = try directory.resourceValues(forKeys: [
			.volumeAvailableCapacityForImportantUsageKey
		])
		if let available = values.volumeAvailableCapacityForImportantUsage,
			available < requiredBytes
		{
			throw InstallerError.insufficientDiskSpace(
				required: requiredBytes, available: available)
		}
	}
}
