// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsCustomization
import ArknightsCustomizationUI
import ArknightsDesignSystem
import ArknightsGameInstallation
import ArknightsGameRuntime
import SwiftUI

package struct OnboardingView: View {
	@Environment(\.launcherTheme) private var theme
	let preferences: LauncherPreferencesController
	/// The active game's preferences. Game steps write here, and shell steps take the game slot
	/// they embed from it, so the shell never reaches into a game's settings.
	let gamePreferences: ArknightsPreferences
	let customization: CustomizationController
	let installation: InstallationController
	let runtimeSelection: RuntimeSelectionController
	let lifecycle: LauncherLifecycleStore
	let presetCatalog: PresetCatalogService
	let canSwitchRegion: Bool
	@Bindable var coordinator: OnboardingCoordinator
	let actions: OnboardingActions
	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@State private var presentedGallery: PresetGalleryDestination?
	@State private var isSkipConfirmationPresented = false
	@State private var scrollPosition = ScrollPosition(edge: .top)

	let retryUpdateCheck: () -> Void

	package init(
		preferences: LauncherPreferencesController,
		gamePreferences: ArknightsPreferences,
		customization: CustomizationController,
		installation: InstallationController,
		runtimeSelection: RuntimeSelectionController,
		lifecycle: LauncherLifecycleStore,
		presetCatalog: PresetCatalogService,
		canSwitchRegion: Bool,
		coordinator: OnboardingCoordinator,
		actions: OnboardingActions,
		retryUpdateCheck: @escaping () -> Void
	) {
		self.preferences = preferences
		self.gamePreferences = gamePreferences
		self.customization = customization
		self.installation = installation
		self.runtimeSelection = runtimeSelection
		self.lifecycle = lifecycle
		self.presetCatalog = presetCatalog
		self.canSwitchRegion = canSwitchRegion
		self.coordinator = coordinator
		self.actions = actions
		self.retryUpdateCheck = retryUpdateCheck
	}

	package var body: some View {
		HStack(spacing: 0) {
			OnboardingProgressRail(
				currentStep: coordinator.step,
				steps: coordinator.steps,
				appVersion: IssueReportURL.appVersion,
				installation: installation,
				runtimeSelection: runtimeSelection,
				lifecycle: lifecycle,
				pauseDownload: actions.pauseDownload,
				pauseRuntime: actions.pauseRuntime,
				resumeRuntime: resumeRuntimeInstall,
				resumeDownload: actions.installOrUpdate,
				retryDownload: actions.installOrUpdate
			)

			Divider()
				.overlay(theme.hairline)

			ZStack(alignment: .bottom) {
				ScrollView {
					Group {
						switch coordinator.step {
						case .server:
							OnboardingRegionView(
								installation: installation,
								updateState: coordinator.updateState,
								requiredSchema: coordinator.requiredSchema,
								canSwitchRegion: canSwitchRegion,
								selectRegion: actions.selectRegion,
								retryUpdateCheck: retryUpdateCheck
							)
						case .install:
							OnboardingInstallView(
								installation: installation,
								lifecycle: lifecycle,
								runtimeSelection: runtimeSelection,
								intelTranslationState: coordinator.intelTranslationState,
								rosettaInstallationState: lifecycle.state.readiness
									.rosettaInstallation,
								chooseInstallDirectory: actions.chooseInstallDirectory,
								locateExistingInstallation: actions.locateExistingInstallation,
								retryIntelTranslation: retryIntelTranslation,
								installRosetta: installRosetta
							)
						case .preferences:
							OnboardingPreferencesView(
								preferences: preferences,
								gamePreferences: gamePreferences,
								customization: customization,
								lifecycle: lifecycle,
								isRerun: coordinator.isRerun,
								resetArtwork: actions.resetArtwork,
								browseArtwork: { presentedGallery = .artwork }
							)
						}
					}
					.id(coordinator.step)
					.transition(stepTransition)
					.padding(.horizontal, LauncherTokens.Spacing.page)
					.padding(.top, LauncherTokens.Spacing.page)
					.padding(.bottom, 96)
				}
				.contentMargins(.top, LauncherTokens.Spacing.page, for: .scrollIndicators)
				.contentMargins(.bottom, LauncherTokens.Spacing.page, for: .scrollIndicators)
				.scrollIndicators(.automatic)
				.scrollPosition($scrollPosition)
				.onChange(of: coordinator.step) {
					scrollPosition.scrollTo(edge: .top)
				}

				FloatingActionFooterFade(height: 76)

				FloatingActionBar {
					if coordinator.updateState.allowsSetup && coordinator.requiredSchema == nil
						&& coordinator.step != .preferences
					{
						CapsuleActionButton(
							title: "Skip Setup",
							systemImage: "forward.end",
							tone: .neutral
						) {
							isSkipConfirmationPresented = true
						}
						.controlSize(.large)
						.alert(
							"Skip setup?",
							isPresented: $isSkipConfirmationPresented
						) {
							Button("Cancel", role: .cancel) {}
								.keyboardShortcut(.defaultAction)
							Button("Skip Anyway") {
								coordinator.skip()
							}
						} message: {
							Text(
								"Setup picks your server, installs the game, and sets basic preferences. You can run it again from Settings → General."
							)
						}
					}
					Spacer()
					if coordinator.step != .server {
						CapsuleActionButton(
							title: "Back",
							systemImage: "chevron.backward",
							tone: .neutral,
							action: coordinator.goBack
						)
						.controlSize(.large)
					}
					CapsuleActionButton(
						title: primaryTitle,
						systemImage: primarySystemImage,
						tone: .accent,
						action: performPrimaryAction
					)
					.controlSize(.large)
					.disabled(!canPerformPrimaryAction)
					.keyboardShortcut(.defaultAction)
				}
				.padding(.horizontal, LauncherTokens.Spacing.page)
				.padding(.bottom, LauncherTokens.Spacing.panel)
			}
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		.background {
			theme.sheetSolid
				.ignoresSafeArea(.container, edges: .top)
		}
		.tint(theme.accentFill)
		.animation(
			LauncherMotion.animation(for: .present, reduceMotion: reduceMotion),
			value: coordinator.step
		)
		.animation(
			LauncherMotion.animation(.crossfade, reduceMotion: reduceMotion),
			value: customization.dynamicThemeHue
		)
		.sheet(item: $presentedGallery) { destination in
			PresetGalleryView(
				catalog: presetCatalog,
				customization: customization,
				lifecycle: lifecycle,
				destination: destination
			)
		}
	}

	// The new page enters from the side it travels toward and the old page fades out. SwiftUI reads
	// a leaving view's transition from its last render, so only the entering page can follow the
	// direction. Reduce Motion keeps the fade alone.
	private var stepTransition: AnyTransition {
		guard !reduceMotion else { return .opacity }
		let edge: Edge = coordinator.direction == .forward ? .trailing : .leading
		return .asymmetric(
			insertion: .move(edge: edge).combined(with: .opacity),
			removal: .opacity
		)
	}

	private var primaryTitle: LocalizedStringResource {
		if coordinator.step == .server {
			return switch coordinator.updateState {
			case .checking: OnboardingUpdateState.checkingTitle
			case .current, .checkFailed: "Continue"
			case .updateRequired(let version): "Install Update \(version)"
			}
		}
		if coordinator.step == .install { return installPlan.primaryTitle }
		if coordinator.step == .preferences { return "Finish Setup" }
		return "Continue"
	}

	private var canPerformPrimaryAction: Bool {
		if coordinator.step == .server {
			switch coordinator.updateState {
			case .checking:
				return false
			case .updateRequired:
				return true
			case .current, .checkFailed:
				return true
			}
		}
		if coordinator.step == .install { return canInstall }
		return true
	}

	private var primarySystemImage: String {
		if coordinator.step == .server, case .updateRequired = coordinator.updateState {
			return "arrow.down.app"
		}
		if coordinator.step == .install, installPlan.needsDownload {
			return installation.hasPartialDownload && !installPlan.runtimeNeedsDownload
				? "arrow.clockwise" : "arrow.down"
		}
		if coordinator.step == .preferences { return "checkmark" }
		return "chevron.forward"
	}

	private func performPrimaryAction() {
		if coordinator.step == .server,
			case .updateRequired = coordinator.updateState
		{
			actions.openLauncherUpdate()
			return
		}
		if coordinator.step == .install {
			performInstallAction()
			return
		}
		coordinator.advance()
	}

	// The game download and runtime install start here and nowhere else. A complete install
	// downloads nothing, so a setup rerun only confirms what is already there. A runtime that is
	// installing for the launcher's lane counts as present: the install owns its download.
	private var installPlan: OnboardingInstallPlan {
		let lane = runtimeSelection.selectedLane
		return OnboardingInstallPlan(
			gameIsInstalled: installation.isInstalled,
			gameIsDownloading: installation.isDownloading,
			runtimeIsInstalled: runtimeSelection.state(for: lane) == .current
				|| runtimeSelection.installingLane == lane
		)
	}

	private var canInstall: Bool {
		let runtimeLane = runtimeSelection.selectedLane
		guard runtimeSelection.availableLanes.contains(runtimeLane) else { return false }
		// The install already runs for this lane, so **Continue** only advances.
		if runtimeSelection.installingLane == runtimeLane { return true }
		guard !runtimeSelection.isInstalling, !coordinator.installRunner.isRunning else {
			return false
		}
		if runtimeLane == .x86 {
			switch coordinator.intelTranslationState {
			case .checking, .waitingForLauncherCheck: return false
			default: break
			}
		}
		let plan = installPlan
		if plan.gameNeedsDownload && !installation.canInstall { return false }
		if plan.runtimeNeedsDownload {
			return lifecycle.activity == .idle || lifecycle.activity.isInstalling
		}
		return true
	}

	// Resuming re-runs the install; the installer continues from its partial archive.
	private func resumeRuntimeInstall() {
		guard let lane = runtimeSelection.pausedLane else { return }
		coordinator.installRunner.installRuntime(lane, startsGameDownload: false, actions: actions)
	}

	private func performInstallAction() {
		let plan = installPlan
		if plan.runtimeNeedsDownload {
			// Like a game download, the install runs in the background while setup advances.
			coordinator.installRunner.installRuntime(
				runtimeSelection.selectedLane,
				startsGameDownload: plan.gameNeedsDownload,
				actions: actions
			)
			coordinator.advance()
			return
		}
		if plan.gameNeedsDownload { actions.installOrUpdate() }
		coordinator.advance()
	}

	private func retryIntelTranslation() {
		Task {
			await coordinator.refreshIntelTranslationAvailability {
				await actions.retryIntelTranslation()
			}
		}
	}

	private func installRosetta() {
		Task {
			let state = await actions.installRosetta()
			await coordinator.refreshIntelTranslationAvailability { state }
		}
	}
}
