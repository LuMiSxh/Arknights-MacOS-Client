// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

extension LauncherViewModel {
	package func selectGame(_ game: Game) {
		guard lifecycle.activity == .idle, activeGame != game else { return }
		settings.activeGame = game
		log.info(.app, "game-switched", ["game": game.rawValue])
		Task { [weak self] in await self?.restoreActiveGameArtwork() }
		switch game {
		case .arknights:
			_ = refreshController.startRefresh(forceGameUpdateCheck: false)
		case .endfield:
			refreshController.cancelRefresh()
		}
	}

	/// Restores the hero and branding of the active game; artwork writers drop results for the other game.
	func restoreActiveGameArtwork() async {
		switch activeGame {
		case .arknights:
			endfieldBrandingSlot.invalidate()
			await customization.restoreInitialArtwork(for: arknights.installation.region)
		case .endfield:
			endfield.installation.refresh()
			await customization.restoreEndfieldArtwork()
			refreshEndfieldBranding()
		}
	}
}
