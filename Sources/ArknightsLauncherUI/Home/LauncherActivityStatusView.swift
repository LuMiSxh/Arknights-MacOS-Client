// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import ArknightsGameInstallation
import ArknightsGameRuntime
import SwiftUI

struct LauncherActivityStatusView: View {
	let lifecycle: LauncherLifecycleStore
	let installation: InstallationController
	let runtimeSelection: RuntimeSelectionController

	var body: some View {
		let status = currentStatus
		ContentSwap(id: status, .text, alignment: .leading) {
			switch status {
			case .runtimeInstall:
				TransferStatusLabel {
					currentStatus == status
						? .line(
							RuntimeInstallPresentation.status(for: runtimeSelection.installProgress)
						)
						: nil
				}
			case .gameDownload:
				TransferStatusLabel { currentStatus == status ? gameDownloadStatus : nil }
			case .needsAttention:
				PlainStatusText(title: Text("Needs attention"))
			case .runtimeUpdateRequired:
				PlainStatusText(title: Text("Runtime update required"))
			case .runtimeSetupRequired:
				PlainStatusText(title: Text("Runtime setup required"))
			case .message(let message):
				PlainStatusText(title: Text(verbatim: message))
			}
		}
	}

	/// Which text shows. Decided by state only, so this view does not re-render on each tick.
	private enum Status: Hashable {
		case runtimeInstall
		case gameDownload
		case needsAttention
		case runtimeUpdateRequired
		case runtimeSetupRequired
		case message(String)
	}

	private var currentStatus: Status {
		if runtimeSelection.isInstalling { return .runtimeInstall }
		let failure = lifecycle.state.presentation.failure
		if lifecycle.activity == .idle, !installation.isDownloading {
			if !runtimeSelection.isSelectedLaneInstalled, runtimeSelection.failure != nil {
				return .needsAttention
			}
			if case .outdated = runtimeSelection.selectedLaneState { return .runtimeUpdateRequired }
			if installation.isInstalled, !installation.isGameUpdateAvailable,
				!runtimeSelection.isSelectedLaneInstalled, failure == nil
			{
				return .runtimeSetupRequired
			}
		}
		let status = lifecycle.state.presentation.status
		if failure == nil,
			status == .downloading || status == .verifyingInstallation || isPausedDownload
		{
			return .gameDownload
		}
		return failure?.blocksGameLaunch == true ? .needsAttention : .message(status.message)
	}

	private var isPausedDownload: Bool {
		lifecycle.state.presentation.status == .paused
			&& installation.hasPartialDownload
			&& lifecycle.state.presentation.failure == nil
	}

	// Reads per-tick progress, so only `TransferStatusLabel` may call it.
	private var gameDownloadStatus: TransferStatusLabel.Status {
		let progress = installation.progress
		let status = lifecycle.state.presentation.status
		let isPaused = isPausedDownload
		let showsSnapshot =
			status == .downloading
			|| (status == .verifyingInstallation && progress?.isVerifying == true)
			|| (isPaused
				&& LauncherDownloadProgressPresentation.fraction(
					for: progress, isActive: false, isPaused: true) != nil)
		guard showsSnapshot else { return .message(status.message) }
		let detail = progress.flatMap { $0.totalBytes > 0 ? $0.transferSummary : nil }
		return .line(
			DownloadStatus(
				title: LauncherDownloadProgressPresentation.title(for: progress, isPaused: isPaused)
					?? status.message,
				widestTitle: LauncherDownloadProgressPresentation.widestTitle(
					isVerifying: progress?.isVerifying == true, isPaused: isPaused),
				detail: detail,
				rate: LauncherDownloadProgressPresentation.transferDetail(
					for: progress, isPaused: isPaused),
				accessibilityValue: LauncherDownloadProgressPresentation.accessibilityValue(
					for: progress, detail: detail, isPaused: isPaused)))
	}
}

private struct PlainStatusText: View {
	let title: Text

	var body: some View {
		title.font(LauncherTokens.Typography.statusTitle)
	}
}

/// The status of a running transfer. Only this leaf reads per-tick progress, so the parent does
/// not re-render on each update.
private struct TransferStatusLabel: View {
	enum Status: Equatable {
		case message(String)
		case line(DownloadStatus)

		/// The line is one identity for every percentage, so a tick never restarts the swap.
		var message: String? {
			if case .message(let message) = self { message } else { nil }
		}
	}

	/// Returns nil once Home shows something else. The label then keeps its last text while it
	/// fades out.
	let current: () -> Status?
	@State private var lastStatus: Status?

	var body: some View {
		let current = current()
		let status = current ?? lastStatus
		ContentSwap(id: status?.message, .text, alignment: .leading) {
			switch status {
			case .message(let message): PlainStatusText(title: Text(verbatim: message))
			case .line(let status): DownloadStatusLine(status: status)
			case nil: EmptyView()
			}
		}
		.onChange(of: current, initial: true) {
			if let current { lastStatus = current }
		}
	}
}
