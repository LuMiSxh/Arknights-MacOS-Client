// SPDX-License-Identifier: MPL-2.0

import Foundation
import Testing

@testable import ArknightsGameInstallation

@Suite("Endfield launcher API")
struct EndfieldLauncherAPITests {
	@Test
	func parsesBrandingAndLauncherReleaseAndRejectsForeignHosts() throws {
		let brandingJSON = Data(
			"""
			{"proxy_rsps": [{"kind": "get_main_bg_image", "get_main_bg_image_rsp": {
			  "main_bg_image": {
			    "url": "https://gl-utils-public.hg-cdn.com/bg.webp",
			    "md5": "b765ab5c1ea93c985fa12569e615fae5",
			    "video_url": "https://gl-utils-public.hg-cdn.com/bg.mp4"}}}]}
			""".utf8)
		let branding = try EndfieldLauncherAPI.parseBranding(brandingJSON)
		#expect(
			branding.launcherBackgroundVideo?.absoluteString
				== "https://gl-utils-public.hg-cdn.com/bg.mp4")
		#expect(branding.launcherBackgroundImageCRC64 == "b765ab5c1ea93c985fa12569e615fae5")

		let foreign = Data(
			"""
			{"proxy_rsps": [{"kind": "get_main_bg_image", "get_main_bg_image_rsp": {
			  "main_bg_image": {"url": "https://evil.example.com/bg.webp"}}}]}
			""".utf8)
		#expect(throws: InstallerError.self) { try EndfieldLauncherAPI.parseBranding(foreign) }

		let launcherJSON = Data(
			"""
			{"version": "1.6.0", "zip_package_url": "https://launcher.hg-cdn.com/gryphlink-1.6.0.zip",
			 "md5": "0123456789abcdef0123456789abcdef", "package_size": "4096"}
			""".utf8)
		let release = try EndfieldLauncherAPI.parseLauncherRelease(launcherJSON)
		#expect(release.version == "1.6.0")
		#expect(release.size == 4096)
	}

	@Test(arguments: [".hidden.zip", ".."])
	func manifestRejectsPartNamesThatEscapeTheDownloadsDirectory(name: String) {
		let json = Data(
			"""
			{"proxy_rsps": [{"get_latest_game_rsp": {"version": "1.0.0", "pkg": {
			  "total_size": "10",
			  "packs": [{"url": "https://beyond.hg-cdn.com/\(name)",
			             "md5": "0123456789abcdef0123456789abcdef", "package_size": "10"}]}}}]}
			""".utf8)
		#expect(throws: (any Error).self) { try EndfieldLauncherAPI.parseBatchManifest(json) }
	}

	@Test
	func manifestRejectsPartSizesThatOverflowTheDownloadTotal() {
		let pack =
			#"{"url": "https://beyond.hg-cdn.com/a.zip.00N", "md5": "0123456789abcdef0123456789abcdef", "package_size": "9223372036854775807"}"#
		let json = Data(
			"""
			{"proxy_rsps": [{"get_latest_game_rsp": {"version": "1.0.0", "pkg": {
			  "total_size": "10", "packs": [\(pack.replacing("00N", with: "001")), \(pack.replacing("00N", with: "002"))]}}}]}
			""".utf8)
		#expect(throws: (any Error).self) { try EndfieldLauncherAPI.parseBatchManifest(json) }
	}
}
