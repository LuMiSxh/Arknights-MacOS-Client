// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsRuntimeTestSupport
import Foundation
import Testing

@testable import ArknightsGameRuntime

struct RuntimeConfigurationTests {
	/// The app bundles this file, so a shape it cannot read would ship a launcher without a runtime.
	@Test
	func readsTheShippedConfiguration() throws {
		let repositoryRoot = (0..<4).reduce(URL(filePath: #filePath)) { url, _ in
			url.deletingLastPathComponent()
		}
		let configuration = try JSONDecoder().decode(
			RuntimeConfiguration.self,
			from: Data(
				contentsOf: repositoryRoot.appending(path: "scripts/config/runtime.json")))

		#expect(
			try configuration.pinnedRuntime(for: .x86).url.lastPathComponent
				== "runtime-x86_64.tar.xz")
		#expect(
			try configuration.pinnedRuntime(for: .arm).url.lastPathComponent
				== "runtime-arm64.tar.xz")
	}

	@Test
	func decodesBothLanePins() throws {
		let configuration = try makeRuntimeConfiguration(
			x86: makeRuntimeLane(deltas: [
				[
					"from": "0.9.0", "url": "https://example.test/delta.tar.xz",
					"sha256": String(repeating: "b", count: 64), "sizeBytes": 2,
				]
			]))

		let x86 = try configuration.pinnedRuntime(for: .x86)
		#expect(x86.lane == .x86)
		#expect(x86.version == "1.0.0")
		#expect(x86.url.absoluteString == "https://example.test/runtime.tar.xz")
		#expect(x86.deltas.map(\.from) == ["0.9.0"])
		#expect(x86.deltas.first?.asset.sizeBytes == 2)
		#expect(x86.sizeBytes == 4)
		#expect(x86.minimumMacOS.majorVersion == 15)
		#expect(x86.components.wine.version == "11.17")

		let arm = try configuration.pinnedRuntime(for: .arm)
		#expect(arm.lane == .arm)
		#expect(arm.minimumMacOS.majorVersion == 26)
		#expect(arm.deltas.isEmpty)
	}

	/// A schema 4 file has other lane keys, so the schema must be read before them.
	@Test
	func rejectsAnotherSchema() {
		let schema4 = Data(#"{"schemaVersion":4,"architecture":"x86","lanes":{}}"#.utf8)

		#expect(throws: RuntimeConfigurationError.unsupportedSchema(4)) {
			_ = try JSONDecoder().decode(RuntimeConfiguration.self, from: schema4)
		}
	}

	@Test(arguments: InvalidLaneConfiguration.allCases)
	private func rejectsAnInvalidLaneConfiguration(scenario: InvalidLaneConfiguration) throws {
		let configuration = try scenario.configuration()

		#expect(throws: RuntimeConfigurationError.self) {
			_ = try configuration.pinnedRuntime(for: .x86)
		}
	}

	private enum InvalidLaneConfiguration: CaseIterable, Sendable {
		case nonHTTPSArchiveURL
		case malformedChecksum
		case unsafeVersion
		case nonHTTPSDeltaURL

		func configuration() throws -> RuntimeConfiguration {
			switch self {
			case .nonHTTPSArchiveURL:
				return try makeRuntimeConfiguration(
					x86: makeRuntimeLane(url: "http://example.test/runtime.tar.xz"))
			case .malformedChecksum:
				return try makeRuntimeConfiguration(x86: makeRuntimeLane(sha256: "00"))
			case .unsafeVersion:
				return try makeRuntimeConfiguration(version: "../1.0.0")
			case .nonHTTPSDeltaURL:
				return try makeRuntimeConfiguration(
					x86: makeRuntimeLane(deltas: [
						[
							"from": "0.9.0", "url": "http://example.test/delta.tar.xz",
							"sha256": String(repeating: "b", count: 64), "sizeBytes": 2,
						]
					]))
			}
		}
	}
}
