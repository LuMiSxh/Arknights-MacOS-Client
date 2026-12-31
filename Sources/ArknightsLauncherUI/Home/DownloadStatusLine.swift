// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import SwiftUI

struct DownloadStatus: Equatable {
	let title: String
	let widestTitle: String
	let detail: String?
	let rate: String?
	let accessibilityValue: String

	/// "Paused · " and "42%", so the label can fade while the percentage stays in place or glides.
	/// A title without a trailing percentage is all label.
	var titleParts: (label: String, percentage: String?) {
		guard let match = title.wholeMatch(of: /(.*?)(\d+%)/) else { return (title, nil) }
		return (String(match.1), String(match.2))
	}
}

/// The Home status line for a transfer: title with percentage, byte detail, and transfer rate.
/// Callers supply plain values, so only the caller that owns progress reads it per tick.
struct DownloadStatusLine: View {
	let status: DownloadStatus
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
					if status.detail != nil || status.rate != nil {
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
		.animation(
			layoutAnimation(waitsForDeparture: status.rate == nil), value: status.rate == nil
		)
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(Text(status.title))
		.accessibilityValue(Text(status.accessibilityValue))
	}

	private var percentageLabel: some View {
		ZStack(alignment: .leading) {
			Text(status.widestTitle)
				.font(LauncherTokens.Typography.statusPercent)
				.monospacedDigit()
				.hidden()
				.accessibilityHidden(true)
			title
				.font(LauncherTokens.Typography.statusPercent)
				.monospacedDigit()
				.fixedSize(horizontal: true, vertical: false)
		}
		.fixedSize(horizontal: true, vertical: false)
	}

	private var title: some View {
		let (label, percentage) = status.titleParts
		return HStack(spacing: 0) {
			if !label.isEmpty {
				Text(label)
					.id(label)
					.transition(textTransition)
			}
			if let percentage {
				Text(percentage)
					.contentTransition(reduceMotion ? .identity : .numericText())
					.animation(
						LauncherMotion.animation(.state, reduceMotion: reduceMotion),
						value: percentage
					)
					.transition(textTransition)
			}
		}
		.animation(layoutAnimation(waitsForDeparture: label.isEmpty), value: label)
	}

	// Reduce Motion moves the texts at once, so a fading one would lie under its neighbor.
	private var textTransition: AnyTransition { reduceMotion ? .identity : .swap(.text) }

	/// Text moves into space that a leaving text frees only after that text is gone.
	private func layoutAnimation(waitsForDeparture: Bool) -> Animation? {
		LauncherMotion.animation(.state, reduceMotion: reduceMotion)?
			.delay(waitsForDeparture ? LauncherMotion.Swap.departureDuration : 0)
	}

	@ViewBuilder
	private func progressDetail(alignment: Alignment) -> some View {
		if let detail = status.detail {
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
		if let rate = status.rate {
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
				.transition(textTransition)
		}
	}
}
