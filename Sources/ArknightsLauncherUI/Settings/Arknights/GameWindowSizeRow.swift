// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import SwiftUI

/// A stored size is custom when it matches neither a preset nor a screen-relative choice.
func isCustomWindowSize(_ size: GameDisplaySize, on screen: GameScreenMetrics?) -> Bool {
	guard !size.isWindowPreset else { return false }
	return screen.flatMap { GameWindowSizeChoice.matching(size, on: $0) } == nil
}

// Windowed sizes are macOS points; the launcher converts them into the game's pixel resolution.
/// Width and height fields for a custom window size, plus the entry to the measuring window.
struct CustomWindowSizeRow: View {
	@Bindable var preferences: ArknightsPreferences
	let isDisabled: Bool
	@State private var widthText = ""
	@State private var heightText = ""
	@State private var hint: LocalizedStringResource?
	@Environment(\.launcherTheme) private var theme
	@Environment(\.openWindow) private var openWindow

	private static var limitHint: LocalizedStringResource {
		let minimum = AppConstants.Game.customWindowMinimum
		let maximum = AppConstants.Game.customWindowMaximumDimension
		return LocalizedStringResource(
			"Enter whole points: width \(minimum.width) to \(maximum), height \(minimum.height) to \(maximum).",
			comment:
				"Window size validation range in macOS points: %1$lld–%2$lld is min/max width, %3$lld–%4$lld is min/max height."
		)
	}

	var body: some View {
		SettingsActionRow(
			title: "Custom size",
			detail: hint,
			help:
				"Width and height in points. Press Return to apply. Measure With a Window… reads the size of a resizable window."
		) {
			HStack(spacing: LauncherTokens.Spacing.control) {
				ThemedTextField(
					"Width", text: $widthText,
					leadingText: LocalizedStringResource(
						"W",
						comment: "Single-letter prefix for the custom window width input field."
					)
				)
				.frame(width: LauncherTokens.Layout.windowSizeFieldWidth)
				Text("×")
					.foregroundStyle(theme.textSecondary)
				ThemedTextField(
					"Height", text: $heightText,
					leadingText: LocalizedStringResource(
						"H",
						comment: "Single-letter prefix for the custom window height input field."
					)
				)
				.frame(width: LauncherTokens.Layout.windowSizeFieldWidth)
				CapsuleActionButton(
					title: "Measure With a Window…", systemImage: "ruler", tone: .neutral
				) {
					openWindow(id: GameWindowMeasureView.sceneID)
				}
			}
			.disabled(isDisabled)
			.onSubmit { applyTypedSize() }
		}
		.onAppear { showStoredSize() }
		.onChange(of: preferences.launchOptions.windowSize) { _, _ in
			hint = nil
			showStoredSize()
		}
	}

	private func showStoredSize() {
		widthText = String(preferences.launchOptions.windowSize.width)
		heightText = String(preferences.launchOptions.windowSize.height)
	}

	/// Applies both fields together. Invalid input restores the stored size and shows the limits.
	private func applyTypedSize() {
		guard
			let width = Int(widthText.trimmingCharacters(in: .whitespaces)),
			let height = Int(heightText.trimmingCharacters(in: .whitespaces)),
			let size = GameDisplaySize.validatedCustom(width: width, height: height)
		else {
			hint = Self.limitHint
			showStoredSize()
			return
		}
		hint = nil
		preferences.launchOptions.windowSize = size
	}
}

/// The window size picker for `GameDisplaySettingsPanel`.
struct GameWindowSizeRow: View {
	@Bindable var preferences: ArknightsPreferences
	let screen: GameScreenMetrics?
	let isDisabled: Bool
	@Binding var showsCustomSize: Bool

	private var options: GameLaunchOptions { preferences.launchOptions }

	private enum WindowSizeSelection: Hashable {
		case choice(GameWindowSizeChoice)
		case exact(GameDisplaySize)
		case custom
	}

	var body: some View {
		let exact = GameDisplaySize.windowOptions(
			fitting: screen?.visibleSize, current: options.windowSize
		).map(WindowSizeSelection.exact)
		let choices =
			screen == nil ? [] : GameWindowSizeChoice.allCases.map(WindowSizeSelection.choice)
		return SettingsActionRow(
			title: "Window size",
			detail:
				"Sets the window size in points, measured like System Settings › Displays. Rendering sets how many pixels the game draws."
		) {
			GlassMenuPicker(
				selection: windowSizeSelection,
				options: (choices + exact + [.custom]).map { ($0, windowSizeTitle($0)) },
				isDisabled: isDisabled,
				dividerBefore: { selection in
					if selection == .custom { return true }
					guard case .exact(let size) = selection,
						let index = exact.firstIndex(of: selection)
					else { return false }
					guard index > 0, case .exact(let previous) = exact[index - 1] else {
						return !choices.isEmpty
					}
					return size.aspectGroup != previous.aspectGroup
				}
			)
		}
	}

	private var windowSizeSelection: Binding<WindowSizeSelection> {
		Binding(
			get: {
				if showsCustomSize { return WindowSizeSelection.custom }
				return screen.flatMap { GameWindowSizeChoice.matching(options.windowSize, on: $0) }
					.map(WindowSizeSelection.choice) ?? .exact(options.windowSize)
			},
			set: { selection in
				showsCustomSize = selection == .custom
				switch selection {
				case .choice(let choice):
					guard let screen else { return }
					preferences.launchOptions.windowSize = choice.size(on: screen)
				case .exact(let size):
					preferences.launchOptions.windowSize = size
				case .custom:
					break
				}
			}
		)
	}

	private func windowSizeTitle(_ selection: WindowSizeSelection) -> String {
		switch selection {
		case .choice(.fillScreen): String(localized: "Fill screen")
		case .choice(.leaveRoom): String(localized: "Compact")
		case .exact(let size): size.displayName
		case .custom: String(localized: "Custom…")
		}
	}
}
