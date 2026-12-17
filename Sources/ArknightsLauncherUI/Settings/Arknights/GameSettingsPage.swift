// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import ArknightsGameRuntime
import SwiftUI

struct GameSettingsPage: View {
	let preferences: ArknightsPreferences
	let gameSession: GameSessionController
	let lifecycle: LauncherLifecycleStore

	var body: some View {
		SettingsPage(
			title: "Game",
			subtitle: "How Arknights looks and plays"
		) {
			if isDisplayLocked, let reason = lifecycle.activity.lockReason {
				SettingsLockBanner(reason: reason)
			}

			GameDisplaySettingsPanel(
				preferences: preferences,
				isLocked: isDisplayLocked,
				metalFXSpatialUpscalingSupported: gameSession.metalFXSpatialUpscalingSupported
			)
			GamePerformanceSettingsPanel(
				preferences: preferences,
				isLocked: gameSession.isGameActive,
				isFrameRateLocked: isDisplayLocked
			)
			GameBatterySaverSettingsPanel(
				preferences: preferences,
				isLocked: gameSession.isGameActive
			)
		}
	}

	/// Display settings and the frame rate also wait for storage migration.
	private var isDisplayLocked: Bool {
		gameSession.isGameActive || lifecycle.activity == .maintaining(.migratingStorage)
	}
}
