// SPDX-License-Identifier: MPL-2.0

import ArknightsDesignSystem
import QuartzCore

extension CATransaction {
	/// Changes layers without Core Animation's implicit animations. `completion` runs when the
	/// explicit animations that `changes` adds have ended.
	static func withoutActions(
		completion: (@MainActor () -> Void)? = nil, _ changes: () -> Void
	) {
		begin()
		setDisableActions(true)
		if let completion {
			setCompletionBlock { MainActor.assumeIsolated(completion) }
		}
		changes()
		commit()
	}
}

extension CAAnimation {
	/// Asks a variable refresh rate display for its full rate, so a melt has as many steps as it can.
	func prefersFullFrameRate() {
		let rate = Float(LauncherMotion.LayerTransition.framesPerSecond)
		preferredFrameRateRange = CAFrameRateRange(
			minimum: rate / 2, maximum: rate, preferred: rate)
	}
}
