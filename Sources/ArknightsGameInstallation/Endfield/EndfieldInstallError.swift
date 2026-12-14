// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

package enum EndfieldInstallError: LocalizedError, LauncherDiagnosticError, SupportCodeProviding,
	Sendable
{
	case invalidArchive(String)
	case rangeBudgetExceeded(limit: Int)
	case missingInstalledConfig(URL)
	case invalidInstalledConfig(String)
	case patchFailed(String)
	case invalidLauncherRelease(String)

	package var supportCode: SupportCode? {
		switch self {
		case .invalidArchive, .patchFailed: .downloadDamaged
		case .rangeBudgetExceeded, .invalidLauncherRelease: .remoteContentInvalid
		case .missingInstalledConfig, .invalidInstalledConfig: .gameFilesMissing
		}
	}

	package var errorDescription: String? {
		switch self {
		case .invalidArchive:
			"The Endfield download archive is damaged or unsafe. Try downloading again."
		case .rangeBudgetExceeded:
			"The Endfield archive index was larger than expected. Try again later."
		case .missingInstalledConfig, .invalidInstalledConfig:
			"The selected folder does not contain a readable Endfield installation."
		case .patchFailed:
			"The incremental Endfield update could not be applied. Try updating again."
		case .invalidLauncherRelease:
			"Could not verify the GRYPHLINK starter files. Check your connection and try again."
		}
	}

	package var diagnosticDescription: String {
		switch self {
		case .invalidArchive(let detail): "Invalid Endfield ZIP archive: \(detail)"
		case .rangeBudgetExceeded(let limit):
			"Endfield central directory exceeded \(limit) ranged bytes."
		case .missingInstalledConfig(let url): "Missing Endfield config.ini at \(url.path)"
		case .invalidInstalledConfig(let detail): "Invalid Endfield config.ini: \(detail)"
		case .patchFailed(let detail): "Endfield incremental patch failed: \(detail)"
		case .invalidLauncherRelease(let detail): "Invalid GRYPHLINK release: \(detail)"
		}
	}
}
