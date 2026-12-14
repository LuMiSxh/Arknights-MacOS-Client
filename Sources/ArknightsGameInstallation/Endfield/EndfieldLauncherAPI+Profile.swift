// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

extension EndfieldLauncherAPI {
	/// Upstream launcher endpoints and identifiers for one server.
	struct ServerProfile: Sendable {
		let batchProxyURL: URL
		let webBatchProxyURL: URL
		let latestGameURL: URL
		let latestLauncherURL: URL
		let appCode: String
		let launcherAppCode: String
		let channel: String
		let subChannel: String
		let language: String

		static func profile(for server: EndfieldServer) -> ServerProfile {
			switch server {
			case .global: global
			case .china: hypergryph(channel: "1")
			case .chinaBilibili: hypergryph(channel: "2")
			}
		}

		private static let global = gateway(
			host: "launcher.gryphline.com",
			appCode: "YDUTE5gscDZ229CW",
			launcherAppCode: "TiaytKBUIEdoEwRT",
			channel: "6",
			language: "en-us"
		)

		/// Both Hypergryph servers share endpoints and app codes; only the channel differs.
		private static func hypergryph(channel: String) -> ServerProfile {
			gateway(
				host: "launcher.hypergryph.com",
				appCode: "6LL0KJuqHBVz33WK",
				launcherAppCode: "abYeZZ16BPluCFyT",
				channel: channel,
				language: "zh-cn"
			)
		}

		private static func gateway(
			host: String,
			appCode: String,
			launcherAppCode: String,
			channel: String,
			language: String
		) -> ServerProfile {
			ServerProfile(
				batchProxyURL: URL(string: "https://\(host)/api/proxy/batch_proxy")!,
				webBatchProxyURL: URL(string: "https://\(host)/api/proxy/web/batch_proxy")!,
				latestGameURL: URL(string: "https://\(host)/api/game/get_latest")!,
				latestLauncherURL: URL(string: "https://\(host)/api/launcher/get_latest")!,
				appCode: appCode,
				launcherAppCode: launcherAppCode,
				channel: channel,
				subChannel: channel,
				language: language
			)
		}
	}
}
