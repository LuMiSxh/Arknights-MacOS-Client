// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

enum DownloadHTTPPolicy {
	private static let hostCharacters: CharacterSet = {
		var characters = CharacterSet.urlHostAllowed
		// URL.host strips the brackets from IP literals, so brackets here are malformed.
		characters.remove(charactersIn: "[]")
		return characters
	}()

	private static let gryphlineArtifactHosts: Set<String> = [
		"launcher.hg-cdn.com",
		"ak-tw.hg-cdn.com",
		"gl-utils-public.hg-cdn.com",
	]

	private static let endfieldAllowedHosts: Set<String> = [
		"launcher.gryphline.com",
		"launcher.hg-cdn.com",
		"beyond.hg-cdn.com",
		"gl-utils-public.hg-cdn.com",
		"web-static.hg-cdn.com",
	]

	// Yostar serves launcher packages from subdomains such as `launcher-pkg-ark-en.yo-star.com`.
	private static let yostarDomain = "yo-star.com"

	static func isAllowedSource(_ url: URL, for region: GameRegion) -> Bool {
		guard isValidHTTPSURL(url), url.port == nil, let host = url.host?.lowercased() else {
			return false
		}

		switch region {
		case .global, .japan, .korea:
			return host == yostarDomain || host.hasSuffix(".\(yostarDomain)")
		case .china, .chinaBilibili:
			return host.hasSuffix(".hycdn.cn")
		case .taiwan:
			return gryphlineArtifactHosts.contains(host)
		}
	}

	package static func isAllowedSource(_ url: URL, for server: EndfieldServer) -> Bool {
		guard isValidHTTPSURL(url), url.port == nil, let host = url.host?.lowercased() else {
			return false
		}
		switch server {
		case .global:
			return endfieldAllowedHosts.contains(host)
		case .china, .chinaBilibili:
			return host == "launcher.hypergryph.com" || host.hasSuffix(".hycdn.cn")
		}
	}

	static func redirectValidator(for region: GameRegion) -> @Sendable (URL) -> Bool {
		{ url in isAllowedSource(url, for: region) }
	}

	package static func redirectValidator(for server: EndfieldServer) -> @Sendable (URL) -> Bool {
		{ url in isAllowedSource(url, for: server) }
	}

	static func isValidHTTPSURL(_ url: URL) -> Bool {
		guard
			url.scheme?.lowercased() == "https",
			url.user == nil,
			url.password == nil,
			let host = url.host,
			!host.isEmpty
		else { return false }

		return host.unicodeScalars.allSatisfy(hostCharacters.contains)
	}
}
