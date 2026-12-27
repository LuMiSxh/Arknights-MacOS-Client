// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

enum RuntimeConfigurationError: Error, Equatable, Sendable {
	case unsupportedSchema(Int)
	case invalidPin(lane: RuntimeLane, reason: String)
}

/// A downloadable runtime file that is verified by size and SHA-256.
struct RuntimeAsset: Sendable, Equatable {
	let url: URL
	let sha256: String
	let sizeBytes: Int

	/// The resumable download file inside a lane's downloads directory.
	func partialFile(in directory: URL) -> URL {
		directory.appending(path: "\(sha256).part")
	}
}

/// A pinned delta that upgrades exactly the installed version `from` to the pinned version.
struct PinnedRuntimeDelta: Sendable, Equatable {
	let from: String
	let asset: RuntimeAsset
}

/// The upstream builds inside one lane's archive that the runtime settings name.
package struct RuntimeComponents: Decodable, Sendable, Equatable {
	package struct Component: Decodable, Sendable, Equatable {
		package let version: String
		package let commit: String
	}

	package let wine: Component
	package let dxmt: Component
}

/// The pinned runtime archive for one lane, taken from `runtime.json`.
package struct PinnedRuntime: Sendable {
	package let lane: RuntimeLane
	package let version: String
	package let url: URL
	package let sha256: String
	package let sizeBytes: Int
	package let minimumMacOS: OperatingSystemVersion
	package let components: RuntimeComponents
	let deltas: [PinnedRuntimeDelta]

	var archiveAsset: RuntimeAsset {
		RuntimeAsset(url: url, sha256: sha256, sizeBytes: sizeBytes)
	}

	/// The record written beside the installed runtime tree.
	var manifest: RuntimeManifest {
		RuntimeManifest(
			architecture: lane,
			runtime: RuntimeManifest.Runtime(version: version, sha256: sha256))
	}
}

/// The runtime contract 5 file: one release, with one pinned archive and its deltas per lane.
package struct RuntimeConfiguration: Decodable, Sendable {
	struct Asset: Decodable {
		let url: String
		let sha256: String
		let sizeBytes: Int
	}

	struct Delta: Decodable {
		let from: String
		let url: String
		let sha256: String
		let sizeBytes: Int
	}

	struct Lane: Decodable {
		let minimumMacOS: String
		let archive: Asset
		let deltas: [Delta]
		let components: RuntimeComponents
	}

	struct Lanes: Decodable {
		private enum CodingKeys: String, CodingKey {
			case x86 = "x86_64"
			case arm = "arm64"
		}

		let x86: Lane
		let arm: Lane

		func lane(_ lane: RuntimeLane) -> Lane {
			switch lane {
			case .x86: x86
			case .arm: arm
			}
		}
	}

	private static let supportedSchemaVersion = 5

	private enum CodingKeys: String, CodingKey {
		case schemaVersion, version, lanes
	}

	let version: String
	let lanes: Lanes

	/// Checks the schema before the rest, so another schema never reads as a damaged file.
	package init(from decoder: any Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		let schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
		guard schemaVersion == Self.supportedSchemaVersion else {
			throw RuntimeConfigurationError.unsupportedSchema(schemaVersion)
		}
		version = try container.decode(String.self, forKey: .version)
		lanes = try container.decode(Lanes.self, forKey: .lanes)
	}

	package static func bundled() throws -> RuntimeConfiguration {
		let data = try BundledResource.runtimeConfiguration.data()
		return try JSONDecoder().decode(Self.self, from: data)
	}

	package func pinnedRuntime(for requestedLane: RuntimeLane) throws -> PinnedRuntime {
		func invalid(_ reason: String) -> RuntimeConfigurationError {
			.invalidPin(lane: requestedLane, reason: reason)
		}
		let lane = lanes.lane(requestedLane)
		guard Self.isSafePathComponent(version) else {
			throw invalid("version is not a path component")
		}
		guard let minimumMacOS = Self.parseMacOSVersion(lane.minimumMacOS) else {
			throw invalid("invalid minimumMacOS \(lane.minimumMacOS)")
		}
		guard let archive = Self.asset(lane.archive) else {
			throw invalid("archive needs an HTTPS URL, a SHA-256, and a positive size")
		}
		let deltas = try lane.deltas.map { delta in
			let file = Asset(url: delta.url, sha256: delta.sha256, sizeBytes: delta.sizeBytes)
			guard Self.isSafePathComponent(delta.from), let asset = Self.asset(file) else {
				throw invalid("deltas has an invalid entry for \(delta.from)")
			}
			return PinnedRuntimeDelta(from: delta.from, asset: asset)
		}
		return PinnedRuntime(
			lane: requestedLane,
			version: version,
			url: archive.url,
			sha256: archive.sha256,
			sizeBytes: archive.sizeBytes,
			minimumMacOS: minimumMacOS,
			components: lane.components,
			deltas: deltas
		)
	}

	// MARK: - Validation

	private static func asset(_ file: Asset) -> RuntimeAsset? {
		guard isSHA256(file.sha256), file.sizeBytes > 0, let url = httpsURL(file.url) else {
			return nil
		}
		return RuntimeAsset(url: url, sha256: file.sha256, sizeBytes: file.sizeBytes)
	}

	static func httpsURL(_ value: String) -> URL? {
		guard let url = URL(string: value), url.scheme == "https",
			let host = url.host, !host.isEmpty
		else {
			return nil
		}
		return url
	}

	static func isSHA256(_ value: String) -> Bool {
		value.utf8.count == 64
			&& value.utf8.allSatisfy {
				($0 >= 48 && $0 <= 57) || ($0 >= 97 && $0 <= 102)
			}
	}

	static func isSafePathComponent(_ value: String) -> Bool {
		!value.isEmpty
			&& value != "."
			&& value != ".."
			&& !value.contains("/")
			&& !value.contains("\\")
			&& !value.utf8.contains(0)
	}

	static func isSafeRelativePath(_ value: String) -> Bool {
		guard !value.isEmpty, !value.hasPrefix("/"), !value.contains("\\"),
			!value.utf8.contains(0)
		else {
			return false
		}
		let components = value.split(separator: "/", omittingEmptySubsequences: false)
		guard components.allSatisfy({ $0 != "." && $0 != ".." && !$0.isEmpty }) else {
			return false
		}
		if let first = components.first, first.count >= 2,
			first[first.index(after: first.startIndex)] == ":"
		{
			return false
		}
		return true
	}

	static func parseMacOSVersion(_ value: String) -> OperatingSystemVersion? {
		let components = value.split(separator: ".", omittingEmptySubsequences: false)
		guard (2...3).contains(components.count) else { return nil }
		let numbers = components.compactMap { Int($0) }
		guard numbers.count == components.count, numbers.allSatisfy({ $0 >= 0 }) else {
			return nil
		}
		return OperatingSystemVersion(
			majorVersion: numbers[0],
			minorVersion: numbers[1],
			patchVersion: numbers.count == 3 ? numbers[2] : 0
		)
	}
}
