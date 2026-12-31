// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsCustomization
import ArknightsDesignSystem
import ArknightsGameInstallation
import ArknightsGameRuntime
import SwiftUI

#if DEBUG
	typealias DeveloperSimulationBinding = Binding<DeveloperSimulationState>
#else
	typealias DeveloperSimulationBinding = Never
#endif

struct LauncherSettingsView: View {
	@Environment(\.launcherTheme) private var theme
	let dependencies: LauncherSettingsDependencies
	let restartOnboarding: () -> Void
	let requestDevDataImport: () -> Void
	let relaunchApplication: () -> Void
	let requestLauncherUpdateCheck: () -> Void
	let openProblemReport: () -> Void
	let developerSimulation: DeveloperSimulationBinding?
	let windowSize: CGSize
	@Environment(\.dismiss) private var dismiss
	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@Binding var selectedSection: SettingsSection
	@State private var pageShift: CGFloat = 0
	@State private var presentedDocument: BundledDocument?
	@Namespace private var railSelection

	private var sheetSize: CGSize {
		let margin = AppConstants.Settings.windowMargin * 2
		return CGSize(
			width: min(
				max(windowSize.width - margin, AppConstants.Settings.minWidth),
				AppConstants.Settings.maxWidth),
			height: min(
				max(windowSize.height - margin, AppConstants.Settings.minHeight),
				AppConstants.Settings.maxHeight))
	}

	var body: some View {
		HStack(spacing: 0) {
			SettingsNavigationRail(
				sections: sections,
				selection: selectedSection,
				lifecycle: dependencies.lifecycle,
				game: dependencies.game,
				runtimeSelection: dependencies.runtimeSelection,
				selectionNamespace: railSelection,
				select: select
			)
			Divider()
				.overlay(theme.hairline)

			ZStack(alignment: .bottomTrailing) {
				ContentSwap(
					id: selectedSection, .page, arrivalOffset: CGSize(width: 0, height: pageShift)
				) {
					switch selectedSection {
					case .arknights(let section):
						arknightsPage(section)
					case .shell(.general):
						GeneralSettingsPage(
							settings: dependencies.settings,
							lifecycle: dependencies.lifecycle,
							restartOnboarding: restartOnboarding,
							requestDevDataImport: requestDevDataImport,
							relaunchApplication: relaunchApplication
						)
					case .shell(.appearance):
						AppearanceSettingsPage(
							settings: dependencies.settings,
							customization: dependencies.customization,
							lifecycle: dependencies.lifecycle,
							presetCatalog: dependencies.presetCatalog,
							actions: dependencies.actions
						) {
							homeScreenGameRows
						}
					case .shell(.integration):
						IntegrationSettingsPage(
							settings: dependencies.settings,
							reminders: dependencies.reminders,
							downloadNotifier: dependencies.downloadNotifier,
							screenshots: dependencies.screenshots
						) {
							reminderGameRows
						}
					case .shell(.updates):
						UpdatesSettingsPage(
							settings: dependencies.settings,
							communication: dependencies.communication,
							lifecycle: dependencies.lifecycle,
							appVersion: IssueReportURL.appVersion,
							actions: dependencies.actions,
							checkLauncherUpdates: requestLauncherUpdateCheck
						)
					case .shell(.runtime):
						RuntimeSettingsPage(
							runtimeSelection: dependencies.runtimeSelection,
							intelTranslation: dependencies.intelTranslation,
							lifecycle: dependencies.lifecycle,
							actions: dependencies.actions
						) {
							runtimeGamePanels
						}
					case .shell(.help):
						HelpSettingsPage(
							settings: dependencies.settings,
							actions: dependencies.actions,
							maintenance: dependencies.actions,
							openProblemReport: openProblemReport,
							game: dependencies.game,
							lifecycle: dependencies.lifecycle
						)
					case .shell(.about):
						AboutSettingsPage(
							launcherIconManager: dependencies.launcherIconManager,
							branding: dependencies.branding,
							revealApplication: dependencies.revealApplication,
							presentedDocument: $presentedDocument
						)
					#if DEBUG
						case .shell(.developer):
							if let developerSimulation {
								DeveloperSettingsPage(
									simulation: developerSimulation
								)
							}
					#endif
					}
				}
				.environment(\.simulatesMissingXcode, simulatesMissingXcode)
				.environment(\.simulatedGameScreens, simulatedGameScreens)
				.frame(maxWidth: .infinity, maxHeight: .infinity)
			}
			.frame(maxWidth: .infinity, maxHeight: .infinity)
			.safeAreaInset(edge: .bottom, spacing: 0) {
				HStack {
					Spacer(minLength: 0)
					FloatingActionBar {
						FloatingDoneButton {
							dismiss()
						}
					}
				}
				.padding(.trailing, LauncherTokens.Spacing.page)
				.padding(.top, LauncherTokens.Spacing.control)
				.padding(.bottom, LauncherTokens.Spacing.panel)
				.background {
					FloatingActionFooterFade(
						height: LauncherTokens.Layout.settingsFooterFade)
				}
			}
		}
		.tint(theme.accentFill)
		.background(theme.sheetTint)
		.animation(
			LauncherMotion.animation(.crossfade, reduceMotion: reduceMotion),
			value: dependencies.customization.dynamicThemeHue
		)
		.onExitCommand(perform: dismiss.callAsFunction)
		.frame(
			minWidth: AppConstants.Settings.minWidth,
			idealWidth: sheetSize.width,
			maxWidth: AppConstants.Settings.maxWidth,
			minHeight: AppConstants.Settings.minHeight,
			idealHeight: sheetSize.height,
			maxHeight: AppConstants.Settings.maxHeight
		)
		.presentationSizing(.fitted)
		.sheet(item: $presentedDocument) { document in
			BundledDocumentView(
				document: document,
				accentColor: dependencies.customization.accentColor
			)
		}
	}

	private var sections: [SettingsSection] {
		SettingsSection.rail(isDeveloperMode: isDeveloperMode)
	}

	/// Moves the selection. The motion grows with the number of rows the indicator crosses, and the
	/// page arrives from the side to which the indicator moves.
	private func select(_ section: SettingsSection) {
		let previous = sections.firstIndex(of: selectedSection) ?? 0
		let next = sections.firstIndex(of: section) ?? 0
		pageShift =
			next < previous
			? -LauncherMotion.Swap.settingsPageShift : LauncherMotion.Swap.settingsPageShift
		withLauncherAnimation(.select, reduceMotion: reduceMotion, hops: abs(next - previous)) {
			selectedSection = section
		}
	}

	private var arknights: ArknightsGame { dependencies.arknights }

	@ViewBuilder
	private func arknightsPage(_ section: ArknightsSettingsSection) -> some View {
		switch section {
		case .game:
			GameSettingsPage(
				preferences: arknights.preferences,
				gameSession: arknights.gameSession,
				lifecycle: dependencies.lifecycle
			)
		case .servers:
			InstallationSettingsPage(
				installation: arknights.installation,
				game: arknights,
				lifecycle: dependencies.lifecycle,
				actions: dependencies.actions,
				maintenance: dependencies.actions
			)
		case .storage:
			StorageOverviewPage(
				controller: dependencies.storageOverview,
				actions: StorageOverviewActions(
					clearGameCaches: arknights.storage.clearGameCache,
					clearGalleryCache: arknights.storage.clearPresetGalleryCache,
					revealLogs: arknights.storage.revealLogs,
					revealApplicationSupport: arknights.storage.revealApplicationSupport
				)
			)
		case .statistics:
			PlaytimeStatisticsPage(
				controller: arknights.playtimeStatistics,
				regions: GameRegion.allCases.filter {
					arknights.installation.isRegionInstalled($0)
				}
			)
		}
	}

	private var homeScreenGameRows: some View {
		ArknightsServerCountdownRow(preferences: arknights.preferences)
	}

	private var reminderGameRows: some View {
		ArknightsResetReminderRegionsRow(
			preferences: arknights.preferences, reminders: dependencies.reminders)
	}

	private var runtimeGamePanels: some View {
		ArknightsRuntimeSettingsPanels(
			preferences: arknights.preferences,
			lane: dependencies.runtimeSelection.selectedLane,
			isLocked: arknights.gameSession.isGameActive
		)
	}

	private var simulatesMissingXcode: Bool {
		#if DEBUG
			developerSimulation?.wrappedValue.xcodeMissing ?? false
		#else
			false
		#endif
	}

	private var simulatedGameScreens: GameScreenList? {
		#if DEBUG
			developerSimulation?.wrappedValue.simulatedGameScreens()
		#else
			nil
		#endif
	}

	private var isDeveloperMode: Bool {
		#if DEBUG
			developerSimulation != nil
		#else
			false
		#endif
	}
}

private struct SettingsNavigationRail: View {
	@Environment(\.launcherTheme) private var theme
	let sections: [SettingsSection]
	let selection: SettingsSection
	let lifecycle: LauncherLifecycleStore
	let game: (any ActiveGameContext)?
	let runtimeSelection: RuntimeSelectionController
	let selectionNamespace: Namespace.ID
	let select: (SettingsSection) -> Void

	var body: some View {
		VStack(alignment: .leading, spacing: 0) {
			// Group captions title the rail, so it has no caption of its own.
			VStack(spacing: LauncherTokens.Spacing.panel) {
				ForEach(SettingsGroup.allCases, id: \.self) { group in
					let groupSections = sections.filter { $0.group == group }
					if !groupSections.isEmpty {
						VStack(alignment: .leading, spacing: 2) {
							NavigationRailCaption(text: group.caption)
								.padding(.horizontal, LauncherTokens.Spacing.control)
							ForEach(groupSections) { section in
								NavigationRailRow(
									title: section.title,
									systemImage: section.systemImage,
									isSelected: selection == section,
									selectionNamespace: selectionNamespace
								) {
									select(section)
								}
							}
						}
					}
				}
			}
			.padding(.horizontal, LauncherTokens.Spacing.content)
			.padding(.top, LauncherTokens.Spacing.page)

			Spacer()

			SettingsOperationStrip(
				lifecycle: lifecycle,
				game: game,
				runtimeSelection: runtimeSelection
			)
			.padding(.horizontal, LauncherTokens.Spacing.panel)
			.padding(.bottom, LauncherTokens.Spacing.panel)
		}
		.frame(width: LauncherTokens.Layout.railWidth)
		.background(theme.footerFill)
	}
}
