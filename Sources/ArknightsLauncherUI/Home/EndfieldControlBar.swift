// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameInstallation
import SwiftUI

struct EndfieldControlBar: View {
	let endfield: EndfieldGame
	let lifecycle: LauncherLifecycleStore

	var body: some View {
		HStack(spacing: LauncherTokens.Spacing.panel) {
			EndfieldStatusText(endfield: endfield)
				.frame(maxWidth: .infinity, alignment: .leading)
			LauncherPrimaryActionView(
				presentation: EndfieldPrimaryActionPresentation(
					endfield: endfield, isIdle: lifecycle.activity == .idle)
			)
		}
		.padding(LauncherTokens.Spacing.panel)
	}
}

struct EndfieldPrimaryActionPresentation: @MainActor PrimaryActionPresenting {
	enum Kind: CaseIterable {
		case stop
		case pause
		case install
		case update
		case play
	}

	let kind: Kind
	let action: () -> Void
	private let isSupported: Bool
	private let isIdle: Bool

	init(endfield: EndfieldGame, isIdle: Bool) {
		let installation = endfield.installation
		let session = endfield.gameSession
		isSupported = session.isSupportedOnThisMac
		self.isIdle = isIdle
		if installation.isDownloading {
			kind = .pause
			action = installation.cancelDownload
		} else if session.isGameActive {
			kind = .stop
			action = session.stopGame
		} else if !isSupported {
			kind = .play
			action = session.launch
		} else if !installation.isInstalled {
			kind = .install
			action = installation.installOrUpdate
		} else if installation.hasUpdateAvailable {
			kind = .update
			action = installation.installOrUpdate
		} else {
			kind = .play
			action = session.launch
		}
	}

	var title: String {
		switch kind {
		case .stop: "Stop"
		case .pause: "Pause"
		case .install: "Install"
		case .update: "Update"
		case .play: "Play"
		}
	}

	var systemImage: String {
		switch kind {
		case .stop: "stop.fill"
		case .pause: "pause.fill"
		case .install, .update: "arrow.down"
		case .play: "play.fill"
		}
	}

	var tone: CapsuleActionTone {
		switch kind {
		case .stop, .pause: .neutral
		case .install, .update, .play: .accent
		}
	}

	var isDisabled: Bool {
		switch kind {
		case .stop, .pause: false
		case .install, .update: !isIdle
		case .play: !isSupported || !isIdle
		}
	}

	var showsHalo: Bool { kind == .play && !isDisabled }

	var help: String {
		switch kind {
		case .stop: "Stop Arknights: Endfield"
		case .pause: "Pause the download. You can resume it later."
		case .install: "Download and verify the official game files"
		case .update: "Download the changed game files"
		case .play:
			isSupported
				? "Start Arknights: Endfield"
				: "Arknights: Endfield requires Apple Silicon and macOS 26.5 or later."
		}
	}
}

// Only this leaf reads per-tick download progress, so the control bar does not re-render on
// each update.
private struct EndfieldStatusText: View {
	let endfield: EndfieldGame
	@Environment(\.launcherTheme) private var theme

	var body: some View {
		VStack(alignment: .leading, spacing: LauncherTokens.Spacing.compact) {
			Text(headline)
				.font(LauncherTokens.Typography.statusTitle)
				.foregroundStyle(theme.textPrimary)
			if let subtitle {
				Text(subtitle)
					.font(.caption)
					.foregroundStyle(theme.textSecondary)
			}
		}
	}

	private var headline: String {
		let installation = endfield.installation
		if !endfield.gameSession.isSupportedOnThisMac { return "Requires macOS 26.5+" }
		if installation.isDownloading {
			if let progress = installation.progress, progress.totalDownloadBytes > 0 {
				let percent = Int(
					Double(progress.downloadedBytes) / Double(progress.totalDownloadBytes) * 100)
				return "Downloading… \(percent)%"
			}
			return "Downloading…"
		}
		if endfield.gameSession.isGameActive { return "Running" }
		if !installation.isInstalled { return "Not installed" }
		if installation.hasUpdateAvailable { return "Update available" }
		return "Ready"
	}

	private var subtitle: String? {
		let installation = endfield.installation
		let server = "\(installation.server.publisherName) \(installation.server.displayName)"
		if let progress = installation.progress {
			let done = DownloadProgressFormatting.byteCount(progress.downloadedBytes)
			let total = DownloadProgressFormatting.byteCount(progress.totalDownloadBytes)
			return "Part \(progress.completedParts)/\(progress.totalParts) · \(done) / \(total)"
		}
		if let version = installation.installedVersion {
			return "Version \(version) · \(server) · ARM64"
		}
		if !endfield.gameSession.isSupportedOnThisMac {
			return "Arknights: Endfield requires Apple Silicon and macOS 26.5 or later."
		}
		return "\(server) · ARM64"
	}
}
