// SPDX-License-Identifier: MPL-2.0

import SwiftUI

extension ContentView {
	#if DEBUG
		/// Opens what the developer preview asked for once the window appears: the update window,
		/// then the Settings page when no sheet blocks it.
		func openDeveloperPreviewRequests() {
			guard let request = model.takeDeveloperPreviewRequest() else { return }
			if request.scenario == .launcherUpdate {
				model.actions.openLauncherUpdate()
			}
			guard let page = request.page, canPresentSettings else { return }
			settingsSection = page
			presentation.request(.settings)
		}

		var developerSimulationBinding: DeveloperSimulationBinding? {
			guard model.isDeveloperMode else { return nil }
			return Binding(
				get: { model.developerSimulation ?? DeveloperSimulationState() },
				set: { model.applyDeveloperSimulation($0) })
		}
		var developerExpandedPill: ExpandedPill? {
			guard let pill = model.developerSimulation?.expandedPill else { return nil }
			switch pill {
			case .music: return .music
			case .version: return .version
			case .status: return .status
			case .none: return nil
			}
		}
		package var developerAccessibilityMusicTitle: String? {
			guard model.isDeveloperMode else { return nil }
			return model.developerAccessibilityMusicTitle
		}
	#else
		func openDeveloperPreviewRequests() {}
		var developerSimulationBinding: DeveloperSimulationBinding? { nil }
		var developerExpandedPill: ExpandedPill? { nil }
		package var developerAccessibilityMusicTitle: String? { nil }
	#endif
}
