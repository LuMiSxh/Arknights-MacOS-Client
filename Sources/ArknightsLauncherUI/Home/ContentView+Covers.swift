// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsDesignSystem
import ArknightsOnboarding
import SwiftUI

// Setup and the launcher update window cover Home. While one fades out, Home already looks active
// but takes no clicks, keys, or VoiceOver focus until the last one is gone.
extension ContentView {
	var setupCover: some View {
		ZStack {
			if onboardingIsPresentable {
				OnboardingView(
					preferences: model.settings,
					gamePreferences: model.arknights.preferences,
					customization: model.customization,
					installation: model.arknights.installation,
					runtimeSelection: model.runtimeSelection,
					lifecycle: model.lifecycle,
					presetCatalog: model.presetCatalog,
					canSwitchRegion: model.refreshController.canSwitchRegion,
					coordinator: onboarding,
					actions: OnboardingActions(
						selectRegion: { model.actions.selectRegion($0) },
						resetArtwork: { model.actions.resetArtwork() },
						installOrUpdate: { model.actions.installOrUpdate() },
						pauseDownload: { model.actions.cancelDownload() },
						chooseInstallDirectory: { model.actions.chooseInstallDirectory() },
						locateExistingInstallation: { model.actions.locateExistingInstallation() },
						installRuntime: { lane in await model.actions.installRuntime(lane) },
						pauseRuntime: { model.actions.pauseRuntimeDownload() },
						openLauncherUpdate: { model.actions.openLauncherUpdate() },
						retryIntelTranslation: {
							await model.actions.refreshIntelTranslationForUI(force: true)
						},
						installRosetta: { await model.actions.installRosetta() }),
					retryUpdateCheck: retryOnboardingUpdateCheck
				)
				.launcherTheme(accent: model.customization.accentColor)
				.modifier(HomeCover(visibleCount: $visibleCoverCount))
				.transition(.coverFade)
			}
		}
		// The startup cover hides setup until it lifts, so setup must be complete by then.
		.animation(
			model.customization.isInitialArtworkPending
				? nil : LauncherMotion.animation(for: .reveal, reduceMotion: reduceMotion),
			value: onboardingIsPresentable
		)
	}

	var launcherUpdateCover: some View {
		ZStack {
			if updateOverlayIsPresented {
				LauncherUpdateOverlay(
					driver: model.communication.launcherUpdateUserDriver,
					phase: model.communication.launcherUpdateUserDriver.phase,
					reduceTransparency: reduceTransparency,
					checkForUpdates: { model.actions.openLauncherUpdate() }
				)
				.launcherTheme(accent: model.customization.accentColor)
				.modifier(HomeCover(visibleCount: $visibleCoverCount))
				// The window plays its own entrance.
				.transition(.asymmetric(insertion: .identity, removal: .coverFade))
			}
		}
		.launcherAnimation(.dismiss, value: updateOverlayIsPresented)
	}
}

/// Counts a cover until its fade ends, which is when SwiftUI reports its disappearance.
private struct HomeCover: ViewModifier {
	@Binding var visibleCount: Int

	func body(content: Content) -> some View {
		content
			.onAppear { visibleCount += 1 }
			.onDisappear { visibleCount -= 1 }
	}
}

extension AnyTransition {
	fileprivate static var coverFade: AnyTransition {
		.inertFade.combined(with: AnyTransition(KeyboardHoldTransition()))
	}
}

/// Drops keys while a cover fades out. Neither the cover nor Home is disabled then, because disabled
/// controls look dimmed: the cover would change as it leaves, and Home would light up after it.
/// Commands of the menu bar still work.
private struct KeyboardHoldTransition: Transition {
	func body(content: Content, phase: TransitionPhase) -> some View {
		content.background {
			if phase == .didDisappear { KeyboardHold() }
		}
	}
}

private struct KeyboardHold: NSViewRepresentable {
	final class HoldView: NSView {
		private var monitor: Any?

		override func viewDidMoveToWindow() {
			if let monitor { NSEvent.removeMonitor(monitor) }
			monitor = nil
			guard let window else { return }
			monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak window] event in
				let isHeld = event.window === window && !event.modifierFlags.contains(.command)
				return isHeld ? nil : event
			}
		}
	}

	func makeNSView(context: Context) -> HoldView { HoldView() }
	func updateNSView(_ nsView: HoldView, context: Context) {}
}
