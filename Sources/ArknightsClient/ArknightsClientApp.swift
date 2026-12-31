// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsAudio
import ArknightsCore
import ArknightsLauncherUI
import ArknightsOnboarding
import SwiftUI

private enum LauncherWindowID {
	static let main = "main"
}

@main
struct ArknightsClientApp: App {
	@NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
	@Environment(\.openWindow) private var openWindow
	@Environment(\.dismissWindow) private var dismissWindow
	@State private var model: LauncherViewModel
	@State private var musicController: BackgroundMusicController
	@State private var onboarding: OnboardingCoordinator

	init() {
		StartupTimeline.shared.mark("app entry")
		#if DEBUG
			let developerPreview = Self.developerPreviewOptions(
				arguments: ProcessInfo.processInfo.arguments)
		#endif
		let model = LauncherViewModel.makeDefault()
		StartupTimeline.shared.mark("composition done")
		#if DEBUG
			model.startDeveloperPreview(developerPreview)
		#endif
		AppDelegate.bootstrapModel = model
		_model = State(wrappedValue: model)
		#if DEBUG
			let initialMusicTitle = model.developerAccessibilityMusicTitle
		#else
			let initialMusicTitle: String? = nil
		#endif
		_musicController = State(
			wrappedValue: BackgroundMusicController(
				lifecycle: model.lifecycle,
				settings: model.settings,
				launcherIconManager: model.launcherIconManager,
				initialMusicTitle: initialMusicTitle,
				openURL: { _ = NSWorkspace.shared.open($0) }
			)
		)
		_onboarding = State(
			wrappedValue: OnboardingCoordinator(
				store: OnboardingProgressStore(defaults: model.preferences.defaults)
			)
		)
	}

	var body: some Scene {
		let registerWindowActions = {
			appDelegate.attach(model: model)
			model.windowController.registerWindowActions(
				open: { openWindow(id: LauncherWindowID.main) },
				close: { dismissWindow(id: LauncherWindowID.main) }
			)
		}

		Window(AppBuildProfile.current.applicationDisplayName, id: LauncherWindowID.main) {
			ContentView(
				model: model,
				musicController: musicController,
				onboarding: onboarding,
				registerQuitPresentationQuery: {
					appDelegate.termination.blockingPresentationForQuit = $0
				},
				registerQuitDismissal: { appDelegate.termination.dismissPresentationForQuit = $0 }
			)
			.frame(minWidth: 880, minHeight: 560)
			.onChange(of: model.settings.launcherAppearance, initial: true) { _, appearance in
				NSApp?.appearance = appearance.nsAppearance
			}
			.onAppear {
				registerWindowActions()
				NSApp?.activate(ignoringOtherApps: true)
			}
			.onDisappear {
				appDelegate.termination.blockingPresentationForQuit = nil
				appDelegate.termination.dismissPresentationForQuit = nil
			}
		}
		.windowStyle(.hiddenTitleBar)
		.defaultSize(width: 1040, height: 680)
		.windowResizability(.contentMinSize)
		.defaultLaunchBehavior(model.windowController.startsHeadless ? .suppressed : .presented)
		.onChange(of: model.windowController.presentationRevision, initial: true) { _, _ in
			registerWindowActions()
		}
		.commands {
			CommandGroup(replacing: .appSettings) {
				Button("Settings…") {
					registerWindowActions()
					appDelegate.openLauncherSettings()
				}
				.keyboardShortcut(",", modifiers: .command)
			}
			CommandMenu("Game") {
				Button("Play") {
					model.actions.launch()
					if model.isACEWarningPending {
						appDelegate.showMainWindow()
					}
				}
				.keyboardShortcut("r", modifiers: .command)
				.disabled(!model.canLaunchGame)
				Button("Stop Game") {
					model.actions.stopGame()
				}
				.keyboardShortcut(".", modifiers: [.command, .shift])
				.disabled(!model.canStopGame)
				Divider()
				Button("Take Screenshot") {
					model.screenshots.takeScreenshot()
				}
				.disabled(!model.screenshots.canTakeScreenshot)
			}
			CommandGroup(replacing: .help) {
				Button("Report a Problem…") {
					model.openProblemReport(source: .helpMenu)
				}
				Button("Save Diagnostics…") {
					Task { await model.actions.saveDiagnostics() }
				}
				.disabled(model.actions.isSavingDiagnostics)
				Divider()
				Button("Troubleshooting Guide") {
					NSWorkspace.shared.open(SupportLinks.troubleshootingGuide)
				}
				Button("Contact Publisher Support…") {
					NSWorkspace.shared.open(
						SupportLinks.contact(for: model.arknights.installation.region))
				}
			}
		}
		MenuBarExtra(
			isInserted: Binding(
				get: { model.windowController.showsMenuBarItem },
				set: { _ in }
			)
		) {
			Text(model.menuBarStatusText)
			Divider()
			Button("Open Launcher") {
				registerWindowActions()
				appDelegate.showMainWindow()
			}
			Button("Settings…") {
				registerWindowActions()
				appDelegate.openLauncherSettings()
			}
			Divider()
			Button("Take Screenshot") {
				model.screenshots.takeScreenshot()
			}
			.disabled(!model.screenshots.canTakeScreenshot)
			Button("Stop Game") {
				model.actions.stopGame()
			}
			.disabled(!model.canStopGame)
			Divider()
			Button("Report a Problem…") {
				model.openProblemReport(source: .menuBar)
			}
			Button {
				appDelegate.termination.requestQuitFromApplication()
			} label: {
				if AppBuildProfile.current.isDevelopment {
					Text(verbatim: "Quit \(AppBuildProfile.current.applicationDisplayName)")
				} else {
					Text("Quit Arknights Client")
				}
			}
		} label: {
			Image(nsImage: Self.menuBarIcon(from: model.launcherIconManager.currentIcon))
				.accessibilityLabel(
					AppBuildProfile.current.isDevelopment
						? Text(verbatim: AppBuildProfile.current.applicationDisplayName)
						: Text("Arknights Client"))
		}
		.onChange(of: model.windowController.presentationRevision, initial: true) { _, _ in
			registerWindowActions()
		}
		Window("Measure Game Window", id: GameWindowMeasureView.sceneID) {
			GameWindowMeasureView(model: model)
		}
		.defaultLaunchBehavior(.suppressed)
		.restorationBehavior(.disabled)
	}

	#if DEBUG
		/// Prints for --list and rejects bad preview options before any model or window exists.
		private static func developerPreviewOptions(
			arguments: [String]
		) -> DeveloperPreviewOptions {
			do {
				let options = try DeveloperPreviewOptions(arguments: arguments)
				if options.listsOptions {
					FileHandle.standardOutput.write(Data(DeveloperPreviewOptions.listing.utf8))
					exit(0)
				}
				return options
			} catch {
				FileHandle.standardError.write(Data((error.message + "\n").utf8))
				exit(2)
			}
		}
	#endif

	private static func menuBarIcon(from source: NSImage) -> NSImage {
		// Trim most of the macOS app icon's transparent squircle margin so the visible squircle
		// fills a crisp 20 pt menu bar icon without clipping its rounded edge.
		let size = NSSize(width: 20, height: 20)
		let paddingRatio =
			(AppConstants.Icon.canvasDimension - AppConstants.Icon.squircleDimension)
			/ (2 * AppConstants.Icon.canvasDimension) * 0.9
		let sourceRect = NSRect(origin: .zero, size: source.size).insetBy(
			dx: source.size.width * paddingRatio,
			dy: source.size.height * paddingRatio
		)
		let image = NSImage(size: size, flipped: false) { rect in
			NSGraphicsContext.current?.imageInterpolation = .high
			source.draw(
				in: rect,
				from: sourceRect,
				operation: .copy,
				fraction: 1
			)
			return true
		}
		image.isTemplate = false
		return image
	}
}
