// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation

extension EndfieldInstalledGame {
	/// Decrypts `<gameDirectory>/config.ini` and reads its `[Game]` section.
	package static func read(from gameDirectory: URL) throws -> EndfieldInstalledGame {
		let configURL = gameDirectory.appending(path: AppConstants.Endfield.configFileName)
		let encrypted: Data
		do {
			encrypted = try BoundedFileReader.readRegularFile(
				at: configURL,
				maximumBytes: AppConstants.Endfield.configFileMaximumBytes
			)
		} catch let error as POSIXError where error.code == .ENOENT {
			throw EndfieldInstallError.missingInstalledConfig(configURL)
		} catch {
			throw EndfieldInstallError.invalidInstalledConfig(error.localizedDescription)
		}
		return try parse(encryptedConfig: encrypted)
	}

	package static func parse(encryptedConfig: Data) throws -> EndfieldInstalledGame {
		let decrypted: Data
		do {
			decrypted = try HypergryphManifestCipher.decrypt(encryptedConfig)
		} catch {
			throw EndfieldInstallError.invalidInstalledConfig("AES-256-CBC decryption failed")
		}
		guard let text = String(data: decrypted, encoding: .utf8) else {
			throw EndfieldInstallError.invalidInstalledConfig("config.ini is not valid UTF-8")
		}
		let sections = parseINI(text)
		let game = sections["Game"] ?? [:]
		guard
			let version = game["version"], !version.isEmpty,
			game["entry"]?.isEmpty == false,
			game["entry_md5"]?.isEmpty == false
		else {
			throw EndfieldInstallError.invalidInstalledConfig(
				"config.ini [Game] is missing version, entry, or entry_md5")
		}
		return EndfieldInstalledGame(version: version)
	}

	static func parseINI(_ text: String) -> [String: [String: String]] {
		var sections: [String: [String: String]] = [:]
		var currentSection: String?
		for rawLine in text.split(whereSeparator: \.isNewline) {
			let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
			if line.isEmpty || line.hasPrefix(";") || line.hasPrefix("#") {
				continue
			}
			if line.hasPrefix("["), line.hasSuffix("]") {
				let name = String(line.dropFirst().dropLast())
				currentSection = name
				if sections[name] == nil { sections[name] = [:] }
			} else if let section = currentSection, let eq = line.firstIndex(of: "=") {
				let key = line[..<eq].trimmingCharacters(in: .whitespaces)
				let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
				sections[section]?[key] = value
			}
		}
		return sections
	}
}
