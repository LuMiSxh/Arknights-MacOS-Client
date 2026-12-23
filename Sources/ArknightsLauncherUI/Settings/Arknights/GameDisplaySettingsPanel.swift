// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import SwiftUI

extension EnvironmentValues {
	/// Developer-simulated displays for the Game display row. Nil reads the connected ones.
	@Entry var simulatedGameScreens: GameScreenList? = nil
}

struct GameDisplaySettingsPanel: View {
	@Environment(\.launcherTheme) private var theme
	@Bindable var preferences: ArknightsPreferences
	let isLocked: Bool
	/// nil while runtime discovery runs. False means the game falls back to Standard.
	let metalFXSpatialUpscalingSupported: Bool?
	@State private var screens = GameScreenMonitor()
	@Environment(\.simulatedGameScreens) private var simulatedGameScreens
	/// Set by the Custom… choice so its fields stay visible even when the size matches a preset.
	@State private var pickedCustomSize = false

	private var options: GameLaunchOptions { preferences.launchOptions }
	private var isSizeLocked: Bool { options.usesGameSettings || isLocked }
	/// A saved custom size reopens with its fields, so the Custom… state derives from the size.
	private var showsCustomSize: Bool {
		pickedCustomSize || isCustomWindowSize(options.windowSize, on: screen)
	}
	/// Reports only the explicit pick; the row reads the derived visibility through the getter.
	private var showsCustomSizeBinding: Binding<Bool> {
		Binding(
			get: { showsCustomSize },
			set: { pickedCustomSize = $0 }
		)
	}
	/// The screen the game opens on, from the connected displays.
	private var resolution: GameScreenResolution? { displayList.resolve(options.display) }
	private var screen: GameScreenMetrics? { resolution?.metrics }
	private var nativeFullscreenSize: GameDisplaySize? { resolution?.fullscreenDisplay.pixelSize }
	private var plan: GameDisplayPlan {
		GameDisplayPlan(
			options: options, backingScaleFactor: resolution?.screen.backingScaleFactor ?? 1,
			fullscreenDisplay: resolution?.fullscreenDisplay)
	}
	private var showsInGameResolutionNote: Bool {
		options.usesGameSettings && plan.gamePixelsPerPoint > 1
			&& !preferences.dismissedInGameResolutionNote
	}

	var body: some View {
		SettingsPanel(title: "Display") {
			if showsDisplayRow {
				SettingsActionRow(
					title: "Game display",
					detail: displayDetail
				) {
					GlassMenuPicker(
						selection: $preferences.launchOptions.display,
						options: displayChoices,
						isDisabled: isLocked
					)
				}
				SettingsHairline()
			}
			SettingsActionRow(
				title: "Override in-game display settings",
				detail:
					"On: the launcher sets mode and resolution at each start. Off: the game uses its own settings.",
				help:
					"Arknights’ own resolution setting counts the pixels the game draws. With the sharpest picture, every window point holds several pixels, so an in-game resolution opens a smaller window than its number suggests."
			) {
				SettingsToggle(
					"Override in-game display settings",
					isOn: launcherDisplayControl
				)
				.disabled(isLocked)
			}
			SettingsHairline()
			SettingsActionRow(
				title: "Display mode",
				detail: displayModeDetail
			) {
				GlassMenuPicker(
					selection: $preferences.launchOptions.displayMode,
					options: GameDisplayMode.allCases.map { ($0, displayModeTitle($0)) },
					isDisabled: isSizeLocked
				)
			}
			SettingsHairline()
			if options.displayMode == .fullscreen {
				GameFullscreenResolutionRow(
					preferences: preferences,
					nativeFullscreenSize: nativeFullscreenSize,
					isDisabled: isSizeLocked
				)
			} else {
				GameWindowSizeRow(
					preferences: preferences,
					screen: screen,
					isDisabled: isSizeLocked,
					showsCustomSize: showsCustomSizeBinding
				)
				if showsCustomSize {
					SettingsHairline()
					CustomWindowSizeRow(preferences: preferences, isDisabled: isSizeLocked)
				}
			}
			SettingsHairline()
			SettingsActionRow(
				title: "Rendering",
				detail: renderingDetail
			) {
				GlassMenuPicker(
					selection: $preferences.launchOptions.renderingMode,
					options: GameRenderingMode.allCases.map { ($0, renderingTitle($0)) },
					isDisabled: isLocked
				)
			}
			SettingsHairline()
			if let renderSize = plan.renderSize {
				SettingsActionRow(
					title: "Render resolution",
					detail: scalingDetail
				) {
					Text(renderSize.displayName)
						.monospacedDigit()
						.foregroundStyle(theme.textSecondary)
				}
				SettingsHairline()
			}
			if showsInGameResolutionNote {
				inGameResolutionNote
				SettingsHairline()
			}
			SettingsActionRow(
				title: "Cursor",
				detail:
					"Sets whether the game shows the macOS pointer or its own cursor. Older runtimes keep the game cursor."
			) {
				AdaptiveSegmentedControl(
					selection: $preferences.usesHardwareCursor,
					options: [true, false],
					isDisabled: isLocked
				) { usesMacPointer in
					if usesMacPointer {
						Text(verbatim: "macOS")
					} else {
						Text("Game")
					}
				}
			}
			if options.usesGameSettings {
				SettingsHairline()
				SettingsFootnote(
					"The game uses the display settings chosen inside Arknights. Turn on Override in-game display settings to change these."
				)
			}
		}
		.task { await screens.observe() }
	}

	// MARK: Game display

	/// The displays the row lists: the connected ones, or the developer simulation's.
	private var displayList: GameScreenList { simulatedGameScreens ?? screens.list }

	/// The row appears with several displays, or when the saved display is not connected.
	private var showsDisplayRow: Bool {
		displayList.screens.count > 1 || resolution?.isFallback == true
	}

	private var displayChoices: [(value: GameDisplayIdentity?, title: String)] {
		var choices: [(value: GameDisplayIdentity?, title: String)] = [
			(nil, String(localized: "Primary display"))
		]
		choices += displayList.screens.map {
			(value: $0.identity as GameDisplayIdentity?, title: $0.identity.name)
		}
		if let saved = options.display, resolution?.isFallback == true {
			choices.append(
				(
					saved,
					String(
						localized: "\(saved.name) (not connected)",
						comment:
							"Disconnected display in picker: %1$@ is the display name (e.g. 'Studio Display (not connected)')."
					)
				))
		}
		return choices
	}

	private var displayDetail: LocalizedStringResource {
		guard resolution?.isFallback == true, let saved = options.display else {
			return
				"Sets the display for fullscreen and the window size. Primary display follows the menu bar."
		}
		return LocalizedStringResource(
			"\(saved.name) is not connected. The game opens on the primary display.",
			comment: "%1$@ is the saved display name (e.g. 'Studio Display')."
		)
	}

	// MARK: Override and render resolution

	private var launcherDisplayControl: Binding<Bool> {
		Binding(
			get: { !preferences.launchOptions.usesGameSettings },
			set: { preferences.launchOptions.usesGameSettings = !$0 }
		)
	}

	private var scalingDetail: LocalizedStringResource {
		switch plan.scaling {
		case .native: "Shown without scaling."
		case .metalFX: "MetalFX upscales it to fit your screen."
		case .stretched: "macOS stretches it to fit your screen."
		}
	}

	private var inGameResolutionNote: some View {
		HStack(alignment: .firstTextBaseline, spacing: LauncherTokens.Spacing.control) {
			Image(systemName: "info.circle")
				.foregroundStyle(theme.textSecondary)
				.accessibilityHidden(true)
			Text(
				"Resolutions inside Arknights count the pixels the game draws. With Retina rendering, "
					+ "choose \(options.windowSize.scaled(by: plan.gamePixelsPerPoint).displayName) in the game for a "
					+ "\(options.windowSize.displayName) window."
			)
			.font(.caption)
			.foregroundStyle(theme.textSecondary)
			.fixedSize(horizontal: false, vertical: true)
			.frame(maxWidth: .infinity, alignment: .leading)
			CapsuleActionButton(
				title: "Got It", systemImage: "checkmark",
				tone: .neutral, presentation: .compact
			) {
				preferences.dismissedInGameResolutionNote = true
			}
		}
	}

	// MARK: Text

	private var displayModeDetail: LocalizedStringResource? {
		options.displayMode == .borderlessWindow ? "Window without a title bar." : nil
	}

	private func displayModeTitle(_ mode: GameDisplayMode) -> String {
		switch mode {
		case .fullscreen: String(localized: "Fullscreen")
		case .windowed: String(localized: "Windowed")
		case .borderlessWindow: String(localized: "Borderless window")
		}
	}

	private var renderingDetail: LocalizedStringResource {
		guard options.renderingMode == .metalFX, metalFXSpatialUpscalingSupported == false else {
			return
				"Sets how the game renders: Retina is sharpest, MetalFX upscales a smaller render, and Standard uses the least GPU."
		}
		return "This runtime has no MetalFX. The game uses Standard rendering."
	}

	private func renderingTitle(_ mode: GameRenderingMode) -> String {
		switch mode {
		case .retina: "Retina"
		case .metalFX:
			metalFXSpatialUpscalingSupported == false
				? String(localized: "MetalFX (unavailable)")
				: "MetalFX"
		case .standard: String(localized: "Standard")
		}
	}

}
