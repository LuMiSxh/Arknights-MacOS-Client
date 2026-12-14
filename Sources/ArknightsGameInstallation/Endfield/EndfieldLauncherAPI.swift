// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation

/// Talks to Gryphline's launcher endpoints for Arknights: Endfield (game manifest, update check,
/// GRYPHLINK starter release, and home-screen video/still branding).
package actor EndfieldLauncherAPI {
	private let fetcher: CheckedHTTPFetcher
	private let defaultServer: EndfieldServer

	package init(
		session: URLSession = .shared,
		server: EndfieldServer = .global,
		clock: any Clock<Duration> = ContinuousClock()
	) {
		fetcher = CheckedHTTPFetcher(
			loader: BoundedHTTPDataLoader(
				session: session,
				maximumBufferedBytes: AppConstants.Network.maximumBufferedStreamBytes
			),
			clock: clock
		)
		self.defaultServer = server
	}

	package func fetchManifest(for server: EndfieldServer? = nil) async throws -> EndfieldManifest {
		let target = server ?? defaultServer
		let profile = ServerProfile.profile(for: target)
		var request = URLRequest(url: profile.batchProxyURL)
		request.httpMethod = "POST"
		request.setValue("application/json", forHTTPHeaderField: "Content-Type")
		request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
		let body: [String: Any] = [
			"seq": "1",
			"proxy_reqs": [
				[
					"kind": "get_latest_game",
					"get_latest_game_req": [
						"appcode": profile.appCode,
						"channel": profile.channel,
						"sub_channel": profile.subChannel,
						"version": "",
						"device_id": UUID().uuidString,
					],
				]
			],
		]
		request.httpBody = try JSONSerialization.data(withJSONObject: body)
		let result = try await fetchJSON(request, server: target)
		return try Self.parseBatchManifest(result.data, server: target)
	}

	package func fetchLatest(
		installedVersion: String?,
		for server: EndfieldServer? = nil
	) async throws -> EndfieldLatestResponse {
		let target = server ?? defaultServer
		let profile = ServerProfile.profile(for: target)
		guard
			var components = URLComponents(
				url: profile.latestGameURL, resolvingAgainstBaseURL: false)
		else { throw LauncherError.invalidResponse }
		var items = [
			URLQueryItem(name: "appcode", value: profile.appCode),
			URLQueryItem(name: "launcher_appcode", value: profile.launcherAppCode),
			URLQueryItem(name: "channel", value: profile.channel),
			URLQueryItem(name: "sub_channel", value: profile.subChannel),
			URLQueryItem(name: "launcher_sub_channel", value: profile.subChannel),
			URLQueryItem(name: "disk_type", value: "0"),
			URLQueryItem(name: "patch_encrypt", value: "true"),
		]
		if let installedVersion, !installedVersion.isEmpty {
			items.append(URLQueryItem(name: "version", value: installedVersion))
		}
		components.queryItems = items
		guard let url = components.url else { throw LauncherError.invalidResponse }
		var request = URLRequest(url: url)
		request.setValue("application/json", forHTTPHeaderField: "Accept")
		request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
		let result = try await fetchJSON(request, server: target)
		return try Self.parseLatestResponse(result.data, server: target)
	}

	package func fetchLauncherRelease(
		for server: EndfieldServer? = nil
	) async throws
		-> GryphlinkLauncherRelease
	{
		let target = server ?? defaultServer
		let profile = ServerProfile.profile(for: target)
		guard
			var components = URLComponents(
				url: profile.latestLauncherURL, resolvingAgainstBaseURL: false)
		else { throw LauncherError.invalidResponse }
		components.queryItems = [
			URLQueryItem(name: "appcode", value: profile.launcherAppCode),
			URLQueryItem(name: "channel", value: profile.channel),
			URLQueryItem(name: "sub_channel", value: profile.subChannel),
			URLQueryItem(name: "target_app", value: "Official"),
		]
		guard let url = components.url else { throw LauncherError.invalidResponse }
		var request = URLRequest(url: url)
		request.setValue("application/json", forHTTPHeaderField: "Accept")
		request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
		let result = try await fetchJSON(request, server: target)
		return try Self.parseLauncherRelease(result.data, server: target)
	}

	package func fetchBranding(for server: EndfieldServer? = nil) async throws -> LauncherBranding {
		let target = server ?? defaultServer
		let profile = ServerProfile.profile(for: target)
		var request = URLRequest(url: profile.webBatchProxyURL)
		request.httpMethod = "POST"
		request.setValue("application/json", forHTTPHeaderField: "Content-Type")
		request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
		let body: [String: Any] = [
			"proxy_reqs": [
				[
					"kind": "get_main_bg_image",
					"get_main_bg_image_req": [
						"appcode": profile.appCode,
						"language": profile.language,
						"channel": profile.channel,
						"sub_channel": profile.subChannel,
						"platform": "Windows",
						"source": "launcher",
					],
				]
			]
		]
		request.httpBody = try JSONSerialization.data(withJSONObject: body)
		let result = try await fetchJSON(request, server: target)
		return try Self.parseBranding(result.data, server: target)
	}

	private func fetchJSON(
		_ request: URLRequest,
		server: EndfieldServer
	) async throws -> HTTPFetchResult {
		try await fetcher.fetch(
			[request],
			policy: HTTPFetchPolicy(
				maximumBytes: AppConstants.Network.yostarAPIResponseMaximumBytes,
				attemptsPerCandidate: AppConstants.Network.maxDownloadAttempts,
				backoffStep: AppConstants.Network.retryBackoffStep
			),
			redirectValidator: DownloadHTTPPolicy.redirectValidator(for: server)
		)
	}
}
