// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import SwiftUI

/// The Home status line for a transfer: title with percentage, byte detail, and transfer rate.
/// Callers supply plain values, so only the caller that owns progress reads it per tick.
struct DownloadStatusLine: View {
	let title: String
	let widestTitle: String
	let detail: String?
	let rate: String?
	let accessibilityValue: String
	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@Environment(\.launcherTheme) private var theme

	var body: some View {
		VStack(alignment: .leading, spacing: LauncherTokens.Spacing.compact) {
			ViewThatFits(in: .horizontal) {
				HStack(
					alignment: .firstTextBaseline, spacing: LauncherTokens.Spacing.content
				) {
					// The title takes the spare width, so the details sit beside the actions.
					percentageLabel
						.frame(maxWidth: .infinity, alignment: .leading)
					progressDetail(alignment: .trailing)
					transferDetail(alignment: .trailing)
				}
				VStack(alignment: .leading, spacing: LauncherTokens.Spacing.compact) {
					percentageLabel
					if detail != nil || rate != nil {
						HStack(
							alignment: .firstTextBaseline, spacing: LauncherTokens.Spacing.control
						) {
							progressDetail(alignment: .leading)
							transferDetail(alignment: .leading)
						}
					}
				}
			}
		}
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(Text(title))
		.accessibilityValue(Text(accessibilityValue))
	}

	private var percentageLabel: some View {
		ZStack(alignment: .leading) {
			Text(widestTitle)
				.font(LauncherTokens.Typography.statusPercent)
				.monospacedDigit()
				.hidden()
				.accessibilityHidden(true)
			Text(title)
				.font(LauncherTokens.Typography.statusPercent)
				.monospacedDigit()
				.contentTransition(reduceMotion ? .identity : .numericText())
				.animation(
					LauncherMotion.animation(.state, reduceMotion: reduceMotion),
					value: title
				)
				.fixedSize(horizontal: true, vertical: false)
		}
		.fixedSize(horizontal: true, vertical: false)
	}

	@ViewBuilder
	private func progressDetail(alignment: Alignment) -> some View {
		if let detail {
			Text(detail)
				.font(.caption)
				.foregroundStyle(theme.textSecondary)
				.monospacedDigit()
				.frame(
					minWidth: AppConstants.HUD.downloadProgressDetailMinWidth,
					alignment: alignment
				)
				.fixedSize(horizontal: false, vertical: true)
				.layoutPriority(1)
		}
	}

	@ViewBuilder
	private func transferDetail(alignment: Alignment) -> some View {
		if let rate {
			Text(rate)
				.monospacedDigit()
				.frame(
					minWidth: AppConstants.HUD.downloadSpeedDetailMinWidth,
					alignment: alignment
				)
				.font(.caption)
				.foregroundStyle(theme.textSecondary)
				.lineLimit(1)
				.accessibilityElement(children: .combine)
		}
	}
}
