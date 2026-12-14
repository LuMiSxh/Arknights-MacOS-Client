// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation

// Pure parsers, tested offline against fixtures.
extension EndfieldLauncherAPI {
	package static func parseBatchManifest(
		_ data: Data, server: EndfieldServer = .global
	) throws
		-> EndfieldManifest
	{
		guard
			let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
			let responses = root["proxy_rsps"] as? [[String: Any]],
			let first = responses.first,
			let latest = first["get_latest_game_rsp"] as? [String: Any],
			let version = latest["version"] as? String,
			let pkg = latest["pkg"] as? [String: Any]
		else { throw LauncherError.invalidResponse }
		return try parsePackage(pkg, version: version, server: server)
	}

	package static func parseLatestResponse(
		_ data: Data, server: EndfieldServer = .global
	) throws
		-> EndfieldLatestResponse
	{
		guard
			let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
			let version = root["version"] as? String,
			isSafeVersion(version)
		else { throw LauncherError.invalidResponse }
		let manifest: EndfieldManifest?
		if let pkg = root["pkg"] as? [String: Any],
			let packs = pkg["packs"] as? [[String: Any]], !packs.isEmpty
		{
			manifest = try parsePackage(pkg, version: version, server: server)
		} else {
			manifest = nil
		}
		let patch = try parsePatch(root["patch"], server: server)
		return EndfieldLatestResponse(
			version: version,
			manifest: manifest,
			patch: patch
		)
	}

	package static func parseLauncherRelease(
		_ data: Data, server: EndfieldServer = .global
	) throws
		-> GryphlinkLauncherRelease
	{
		guard
			let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
			let version = root["version"] as? String,
			version.wholeMatch(of: /\d+(\.\d+)+/) != nil,
			let urlString = root["zip_package_url"] as? String,
			let url = URL(string: urlString),
			let rawMD5 = root["md5"] as? String,
			let size = parseNonNegativeInt64(root["package_size"])
		else {
			throw EndfieldInstallError.invalidLauncherRelease("missing required fields")
		}
		guard DownloadHTTPPolicy.isAllowedSource(url, for: server) else {
			throw InstallerError.invalidRemoteAsset(url)
		}
		let md5 = rawMD5.lowercased()
		guard ManifestChecksum.isMD5(md5) else {
			throw EndfieldInstallError.invalidLauncherRelease("invalid MD5")
		}
		return GryphlinkLauncherRelease(version: version, url: url, md5: md5, size: size)
	}

	package static func parseBranding(
		_ data: Data, server: EndfieldServer = .global
	) throws
		-> LauncherBranding
	{
		guard
			let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
			let responses = root["proxy_rsps"] as? [[String: Any]],
			let match = responses.first(where: { ($0["kind"] as? String) == "get_main_bg_image" }),
			let rsp = match["get_main_bg_image_rsp"] as? [String: Any],
			let main = rsp["main_bg_image"] as? [String: Any]
		else { throw LauncherError.invalidResponse }

		let imageURL = try validatedOptionalURL(main["url"], server: server)
		let videoURL = try validatedOptionalURL(main["video_url"], server: server)
		guard imageURL != nil || videoURL != nil else { throw LauncherError.invalidResponse }

		let rawMD5 = (main["md5"] as? String)?.lowercased()
		let md5: String?
		if let rawMD5, !rawMD5.isEmpty {
			guard ManifestChecksum.isMD5(rawMD5) else { throw LauncherError.invalidResponse }
			md5 = rawMD5
		} else {
			md5 = nil
		}
		return LauncherBranding(
			launcherBackgroundImage: imageURL,
			launcherBackgroundImageCRC64: md5,
			launcherBackgroundVideo: videoURL,
			privacyPolicy: nil,
			userAgreement: nil,
			noticePopOpen: false,
			noticeContent: nil
		)
	}

	private static func parsePackage(
		_ pkg: [String: Any],
		version: String,
		server: EndfieldServer
	) throws -> EndfieldManifest {
		guard isSafeVersion(version),
			let rawPacks = pkg["packs"] as? [[String: Any]], !rawPacks.isEmpty,
			let installedSize = parseNonNegativeInt64(pkg["total_size"])
		else { throw LauncherError.invalidResponse }

		var seenNames = Set<String>()
		let parts: [EndfieldPart] = try rawPacks.map { pack in
			guard
				let urlString = pack["url"] as? String,
				let url = URL(string: urlString),
				let rawMD5 = pack["md5"] as? String,
				let size = parseNonNegativeInt64(pack["package_size"])
			else { throw LauncherError.invalidResponse }
			guard DownloadHTTPPolicy.isAllowedSource(url, for: server) else {
				throw InstallerError.invalidRemoteAsset(url)
			}
			let name = url.lastPathComponent
			let md5 = rawMD5.lowercased()
			guard isSafePartName(name), seenNames.insert(name).inserted,
				ManifestChecksum.isMD5(md5)
			else { throw LauncherError.invalidResponse }
			return EndfieldPart(name: name, url: url, md5: md5, size: size)
		}

		guard EndfieldManifest.checkedDownloadSize(of: parts) != nil else {
			throw LauncherError.invalidResponse
		}
		return EndfieldManifest(version: version, parts: parts, installedSize: installedSize)
	}

	private static func parsePatch(_ raw: Any?, server: EndfieldServer) throws -> EndfieldPatch? {
		guard let dict = raw as? [String: Any] else { return nil }
		var candidates: [Any?] = [dict["url"]]
		if let patches = dict["patches"] as? [Any] {
			for entry in patches {
				if let entryDict = entry as? [String: Any] {
					candidates.append(entryDict["url"])
				} else {
					candidates.append(entry)
				}
			}
		}
		var urls: [URL] = []
		for candidate in candidates {
			if let url = try validatedOptionalURL(candidate, server: server) {
				urls.append(url)
			}
		}
		let verifyURL = try validatedOptionalURL(dict["v2_verify_files_url"], server: server)
		let verifyMD5 = try validatedOptionalMD5(dict["v2_verify_files_md5"])
		let cdKey = (dict["cd_key"] as? String).flatMap { $0.isEmpty ? nil : $0 }
		return EndfieldPatch(
			urls: urls,
			verifyURL: verifyURL,
			verifyMD5: verifyMD5,
			verifySize: parseNonNegativeInt64(dict["v2_verify_files_size"]),
			cdKey: cdKey,
			totalSize: parseNonNegativeInt64(dict["total_size"])
		)
	}

	private static func validatedOptionalURL(_ raw: Any?, server: EndfieldServer) throws -> URL? {
		guard let string = raw as? String, !string.isEmpty else { return nil }
		guard let url = URL(string: string) else { throw LauncherError.invalidResponse }
		guard DownloadHTTPPolicy.isAllowedSource(url, for: server) else {
			throw InstallerError.invalidRemoteAsset(url)
		}
		return url
	}

	private static func validatedOptionalMD5(_ raw: Any?) throws -> String? {
		guard let string = raw as? String, !string.isEmpty else { return nil }
		let lower = string.lowercased()
		guard ManifestChecksum.isMD5(lower) else { throw LauncherError.invalidResponse }
		return lower
	}

	private static func isSafeVersion(_ value: String) -> Bool {
		!value.isEmpty && value.wholeMatch(of: /[0-9A-Za-z._-]+/) != nil
	}

	private static func isSafePartName(_ value: String) -> Bool {
		value.wholeMatch(of: /[A-Za-z0-9_-][A-Za-z0-9._-]*/) != nil
	}

	private static func parseNonNegativeInt64(_ raw: Any?) -> Int64? {
		if let number = raw as? Int64, number >= 0 { return number }
		if let number = raw as? Int, number >= 0 { return Int64(number) }
		if let string = raw as? String, let number = Int64(string), number >= 0 { return number }
		return nil
	}
}
