// SPDX-License-Identifier: MPL-2.0

import Foundation

package struct GameConfiguration: Codable, Sendable {
	package let gameLatestVersion: String
	package let gameLatestFilePath: String
	let gameStartExeName: String
	package let gameStartParams: [String]

	package init(
		gameLatestVersion: String,
		gameLatestFilePath: String,
		gameStartExeName: String,
		gameStartParams: [String]
	) {
		self.gameLatestVersion = gameLatestVersion
		self.gameLatestFilePath = gameLatestFilePath
		self.gameStartExeName = gameStartExeName
		self.gameStartParams = gameStartParams
	}

	package var executableName: String {
		gameStartExeName.lowercased().hasSuffix(".exe")
			? gameStartExeName
			: "\(gameStartExeName).exe"
	}

	private enum CodingKeys: String, CodingKey {
		case gameLatestVersion
		case gameLatestFilePath
		case gameStartExeName
		case gameStartParams
	}

	package init(from decoder: any Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		gameLatestVersion = try container.decode(String.self, forKey: .gameLatestVersion)
		gameLatestFilePath = try container.decode(String.self, forKey: .gameLatestFilePath)
		let executable = try container.decode(String.self, forKey: .gameStartExeName)
		guard Self.isSafeExecutableBasename(executable) else {
			throw DecodingError.dataCorruptedError(
				forKey: .gameStartExeName, in: container,
				debugDescription: "gameStartExeName must be a non-empty executable basename")
		}
		gameStartExeName = executable
		gameStartParams = try container.decode([String].self, forKey: .gameStartParams)
	}

	private static func isSafeExecutableBasename(_ value: String) -> Bool {
		!value.isEmpty && value != "." && value != ".."
			&& !value.contains { $0 == "/" || $0 == "\\" || $0.isNewline || $0.asciiValue == 0 }
	}
}
