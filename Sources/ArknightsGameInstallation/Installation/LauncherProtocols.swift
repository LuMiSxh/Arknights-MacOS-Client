// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

/// The Yostar network surface used by refresh and installation flows; lets tests substitute a
/// fixture instead of hitting the live API.
package protocol LauncherAPIProviding: Sendable {
	func gameConfiguration(region: GameRegion) async throws -> GameConfiguration
	func branding(region: GameRegion) async throws -> LauncherBranding
	func cdnConfiguration(region: GameRegion) async throws -> CDNConfiguration
	func manifest(
		for configuration: GameConfiguration, region: GameRegion
	) async throws
		-> GameManifest
}

/// The installer surface owned by `InstallationController`, so tests can substitute a fixture
/// instead of downloading real game files.
package protocol GameInstalling: Sendable {
	func install(
		configuration: GameConfiguration,
		region: GameRegion,
		into installDirectory: URL,
		verifyAllExistingFiles: Bool,
		progress: @escaping @Sendable (DownloadProgress) async -> Void
	) async throws -> InstallResult

	func verify(
		configuration: GameConfiguration,
		region: GameRegion,
		in installDirectory: URL,
		progress: @escaping @Sendable (DownloadProgress) async -> Void
	) async throws -> GameFileVerification

	/// Removes files an older install left behind, once per cleanup generation. Returns nil when
	/// the install state is absent or already cleaned.
	func cleanObsoleteFiles(
		in installDirectory: URL
	) async throws -> ObsoleteFileRemoval?

	func uninstall(
		from installDirectory: URL, scope: UninstallScope
	) async throws
		-> UninstallOutcome
}

extension LauncherAPI: LauncherAPIProviding {}
extension GameInstaller: GameInstalling {}
