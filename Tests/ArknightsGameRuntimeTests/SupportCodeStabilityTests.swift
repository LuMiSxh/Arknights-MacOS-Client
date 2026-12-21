// SPDX-License-Identifier: MPL-2.0

import Foundation
import Testing

@testable import ArknightsCore
@testable import ArknightsCustomization
@testable import ArknightsGameInstallation
@testable import ArknightsGameRuntime

// Edit only this table when a `LauncherError` case changes. Each row pins the
// support code of one case. Message text is copy and is not pinned here.
private let supportCodeStabilityCases: [(any LauncherDiagnosticError & Sendable, SupportCode?)] = [
	(LauncherError.invalidResponse, .remoteContentInvalid),
	(LauncherError.server(code: 500, message: "test"), .serviceError),
	(InstallerError.invalidManifestPath("../test"), .manifestUnsafe),
	(InstallerError.duplicateManifestPath("a"), .manifestUnsafe),
	(InstallerError.conflictingManifestPaths("a", "b"), .manifestUnsafe),
	(
		InstallerError.symbolicLinkInInstallPath(URL(filePath: "/tmp/test")),
		.installFolderUnusable
	),
	(
		InstallerError.invalidDownloadResponse(status: 404, path: "game.bin"),
		.downloadDamaged
	),
	(
		LauncherError.remoteContentTooLarge(
			URL(string: "https://cdn.example/game.bin")!, maximumBytes: 1_000_000),
		.remoteContentInvalid
	),
	(
		CustomizationError.invalidRemoteAsset(URL(string: "http://cdn.example/a")!),
		.remoteContentInvalid
	),
	(
		CustomizationError.invalidPresetImage(URL(string: "https://cdn.example/p.png")!),
		.artworkImageInvalid
	),
	(CustomizationError.invalidCustomImage(URL(filePath: "/tmp/c.txt")), .artworkImageInvalid),
	(
		CustomizationError.emptyPresetImage(URL(string: "https://cdn.example/p.png")!),
		.remoteContentInvalid
	),
	(
		CustomizationError.bundledResourceDamaged(.corrupt(path: "a.jpg", reason: "bad")),
		.bundledResourceDamaged
	),
	(CustomizationError.cannotEncodeAppIcon, .appIconFailed),
	(CustomizationError.cannotSetAppIcon, .appIconFailed),
	(
		InstallerError.downloadedSizeMismatch(path: "a.bin", expected: 10, actual: 5),
		.downloadDamaged
	),
	(
		InstallerError.checksumMismatch(path: "a.bin", expected: "x", actual: "y"),
		.downloadDamaged
	),
	(InstallerError.cannotCreateFile(URL(filePath: "/tmp/f")), .installFolderUnusable),
	(
		InstallerError.unsafeInstallerTemporaryFile(URL(filePath: "/tmp/t")),
		.installFolderUnusable
	),
	(InstallerError.installDirectoryInUse(URL(filePath: "/tmp/i")), .installationBusy),
	(InstallerError.missingConfiguration, .serviceError),
	(GameRuntimeError.gameNotInstalled(URL(filePath: "/tmp/g")), .gameFilesMissing),
	(
		InstallerError.insufficientDiskSpace(required: 2_000_000_000, available: 1_000_000),
		.insufficientDiskSpace
	),
	(
		RuntimeSelectionError.installFailure(
			RuntimeInstallError.insufficientDiskSpace(
				required: 2_000_000_000, available: 1_000_000),
			lane: .arm
		),
		.insufficientDiskSpace
	),
	(GameRuntimeError.wineRuntimeMissing, .bundledRuntimeDamaged),
	(GameRuntimeError.rosettaMissing, .rosettaMissing),
	(GameRuntimeError.rosettaDisabledByGameTestMode, .intelTranslationBlocked),
	(GameRuntimeError.intelTranslationUnavailable, .intelTranslationBlocked),
	(GameRuntimeError.intelTranslationUnsupported, .intelTranslationBlocked),
	(GameRuntimeError.runtimeWindowTimeout, .gameWindowTimeout),
	(GameRuntimeError.runtimeConfiguration("cfg"), .runtimeSetupFailed),
	(GameRuntimeError.gameCompatibility("shim"), .compatibilitySetupFailed),
	(
		GameRuntimeError.runtimeExited(status: 1, log: URL(filePath: "/tmp/wine.log")),
		.gameClosedUnexpectedly
	),
	(
		GameRuntimeError.launchHelperFailed("spawn denied"),
		.bilibiliLoginUnavailable
	),
	(CustomizationError.presetServiceFailed(status: 503), .serviceError),
	(CustomizationError.presetNetworkFailed(detail: "offline"), .networkUnavailable),
	(LauncherError.storageMigrationFailed("disk"), .dataMigrationFailed),
	(DiagnosticsError(detail: "ditto exited with status 1"), .localFileFailed),
	(IconPublicationSnapshotError(diagnosticDescription: "changed"), .appIconFailed),
]

// Plain file-system errors reach the controllers without a launcher wrapper, so they are pinned
// per controller. The runtime controller is checked alone because installation resolves first.
private let storageErrorStabilityCases: [(any Error, SupportCode)] = [
	(POSIXError(.ENOSPC), .insufficientDiskSpace),
	(CocoaError(.fileWriteOutOfSpace), .insufficientDiskSpace),
	(POSIXError(.EROFS), .localFileFailed),
	(CocoaError(.fileWriteNoPermission), .localFileFailed),
]

@MainActor
struct SupportCodeStabilityTests {
	@Test(arguments: supportCodeStabilityCases)
	func supportCodeIsPinned(
		_ error: any LauncherDiagnosticError & Sendable,
		_ code: SupportCode?
	) {
		#expect(resolvedSupportCode(for: error) == code)
	}

	/// Gallery and storage failures reach the failure window through the lifecycle store alone.
	@Test(arguments: supportCodeStabilityCases)
	func lifecycleStoreResolvesFeatureCodes(
		_ error: any LauncherDiagnosticError & Sendable,
		_ code: SupportCode?
	) throws {
		guard error is LauncherError || error is IconPublicationSnapshotError else { return }
		#expect(LauncherLifecycleStore.supportCode(for: error) == code)
	}

	@Test(arguments: storageErrorStabilityCases)
	func installationStorageCodeIsPinned(_ error: any Error, _ code: SupportCode) {
		#expect(InstallationController.supportCode(for: error) == code)
	}

	@Test(arguments: storageErrorStabilityCases)
	func runtimeStorageCodeIsPinned(_ error: any Error, _ code: SupportCode) {
		#expect(GameSessionController.supportCode(for: error) == code)
	}

	/// Installation and runtime may both handle one case, and they must agree on its code.
	/// The first non-nil code is the published code for that case.
	private func resolvedSupportCode(for error: any LauncherDiagnosticError) -> SupportCode? {
		InstallationController.supportCode(for: error)
			?? GameSessionController.supportCode(for: error)
			?? (error as? any SupportCodeProviding)?.supportCode
	}
}
