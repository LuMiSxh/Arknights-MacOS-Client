// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameInstallation
import Foundation

/// Failures raised while preparing, starting, and monitoring the Windows runtime and game process.
package enum GameRuntimeError: LocalizedError, LauncherDiagnosticError, Sendable {
	case gameNotInstalled(URL)
	case rosettaMissing
	case rosettaDisabledByGameTestMode
	case intelTranslationUnavailable
	case intelTranslationUnsupported
	case runtimeWindowTimeout
	case runtimeConfiguration(String)
	case gameCompatibility(String)
	case runtimeExited(status: Int32, log: URL)
	case launchHelperFailed(String)

	package var errorDescription: String? {
		switch self {
		case .gameNotInstalled:
			String(
				localized:
					"Arknights.exe was not found in the install folder. Install the game or locate an existing installation."
			)
		case .rosettaMissing:
			String(
				localized:
					"Rosetta 2 is required to run the x86_64 runtime. Choose Install Rosetta 2…, then check again."
			)
		case .rosettaDisabledByGameTestMode:
			String(
				localized:
					"On macOS 27 beta, Legacy Game Test Mode disables the Rosetta translation required by Wine. Run \"sudo game-test-tool disable\" in Terminal, restart your Mac, then check again."
			)
		case .intelTranslationUnavailable:
			String(
				localized:
					"macOS could not start the Intel-based Wine runtime. Check that Rosetta 2 is installed and restart your Mac before trying again."
			)
		case .intelTranslationUnsupported:
			String(
				localized:
					"Rosetta 2 is not available on macOS 28 and later. Set Runtime choice to Automatic in the Danger zone of Settings → Runtime."
			)
		case .runtimeWindowTimeout:
			String(
				localized:
					"Arknights did not open a window within \(AppConstants.Timeouts.windowReadiness.components.seconds) seconds. Check the Wine log in Settings and try again."
			)
		case .runtimeConfiguration:
			String(
				localized:
					"The Windows runtime could not complete the operation. Check the Wine log in Settings and try again."
			)
		case .gameCompatibility:
			String(
				localized:
					"Game-file compatibility setup could not be completed. Repair the game files and try again."
			)
		case .runtimeExited:
			String(
				localized:
					"Arknights closed unexpectedly. Check the Wine log in Settings and try again.")
		case .launchHelperFailed:
			String(
				localized:
					"The Bilibili sign-in helper could not start. Check the Wine log in Settings and try again."
			)
		}
	}

	package var diagnosticDescription: String {
		switch self {
		case .gameNotInstalled(let url): "Arknights.exe was not found: \(url.path)"
		case .runtimeConfiguration(let message):
			"The Windows runtime could not be configured: \(message)"
		case .gameCompatibility(let message):
			"Game compatibility setup could not be completed: \(message)"
		case .launchHelperFailed(let message):
			"The Bilibili window controller could not start: \(message)"
		case .runtimeExited(let status, let log):
			"The Windows runtime exited with status \(status). See \(log.path)."
		case .rosettaMissing:
			"Rosetta 2 is required to run the x86_64 runtime. Choose Install Rosetta 2…, then check again."
		case .rosettaDisabledByGameTestMode:
			"On macOS 27 beta, Legacy Game Test Mode disables the Rosetta translation required by Wine. Run \"sudo game-test-tool disable\" in Terminal, restart your Mac, then check again."
		case .intelTranslationUnavailable:
			"macOS could not start the Intel-based Wine runtime. Check that Rosetta 2 is installed and restart your Mac before trying again."
		case .intelTranslationUnsupported:
			"Rosetta 2 is not available on macOS 28 and later. Set Runtime choice to Automatic in the Danger zone of Settings → Runtime."
		case .runtimeWindowTimeout:
			"Arknights did not open a window within \(AppConstants.Timeouts.windowReadiness.components.seconds) seconds. Check the Wine log in Settings and try again."
		}
	}

	static func mappingCompatibilityFailure(_ error: any Error) -> any Error {
		guard case GameCompatibilityError.setupFailed(let message) = error else { return error }
		return GameRuntimeError.gameCompatibility(message)
	}
}
