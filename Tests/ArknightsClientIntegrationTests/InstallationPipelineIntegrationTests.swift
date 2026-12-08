// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameRuntime
import Foundation
import Testing

@testable import ArknightsGameInstallation
@testable import ArknightsInfrastructure
@testable import ArknightsLauncherUI
@testable import ArknightsOnboarding

private typealias Key = LauncherPreferencesStore.Key

@Suite(
	"Fresh onboarding and installation",
	.enabled(
		if: IntegrationTestGate.isEnabled,
		Comment(rawValue: IntegrationTestGate.disabledComment)
	),
	.serialized
)
@MainActor
struct InstallationPipelineIntegrationTests {
	@Test
	func onboardingInstallsAndPersistsIntoAnIsolatedEnvironment() async throws {
		let environment = try IntegrationTestEnvironment()
		defer { environment.cleanUp() }
		let network = try LocalFixtureNetwork()
		environment.route.handler = network.response(for:)

		let installDirectory = environment.paths.gameInstall(for: .global)
		environment.preferences.setSelectedRegion(.global)
		environment.preferences.setInstallDirectory(installDirectory, for: .global)
		environment.preferences.set(false, for: Key.automaticGameUpdates)
		environment.preferences.set(false, for: Key.automaticLauncherUpdates)
		environment.preferences.set(false, for: Key.announcementsEnabled)
		environment.preferences.set(false, for: Key.playsLauncherMusic)

		let api = LauncherAPI(session: environment.session)
		let installer = GameInstaller(
			api: api,
			session: environment.session,
			compatibilityManager: GameCompatibilityManager(active: [])
		)
		let model = LauncherViewModel(
			api: api,
			installer: installer,
			paths: environment.paths,
			preferences: environment.preferences,
			gameCompatibilityManager: GameCompatibilityManager(active: []),
			checkIntelTranslation: {
				IntelTranslationCheck(state: .available, diagnostics: "integration-fixture")
			},
			arguments: []
		)
		_ = await model.waitForStartup()
		let configuration = try #require(model.arknights.installation.configuration)

		let onboardingStore = OnboardingProgressStore(defaults: environment.defaults)
		let onboarding = OnboardingCoordinator(store: onboardingStore, games: [.arknights])
		await onboarding.startIfNeeded(
			isDeveloperMode: false,
			isOnboardingPreview: false,
			gameIsInstalled: model.arknights.installation.isInstalled,
			checkForUpdates: { .current },
			checkIntelTranslation: { .available }
		)
		#expect(onboarding.isPresented)

		model.arknights.installation.startInstallation(launchAfterCompletion: false)
		await model.arknights.installation.waitForCurrentInstallation()

		let payloadURL = installDirectory.appending(path: "Arknights.exe")
		let expectedPayload = try LocalFixtureNetwork.fixture(
			named: "fixture-payload", extension: "bin")
		#expect(configuration.gameLatestVersion == "1.2.3")
		#expect(configuration.executableName == "Arknights.exe")
		#expect(model.arknights.installation.isInstalled)
		#expect(model.arknights.installation.installedVersion == "1.2.3")
		#expect(try Data(contentsOf: payloadURL) == expectedPayload)
		#expect(
			!FileManager.default.fileExists(atPath: payloadURL.appendingPathExtension("part").path))

		do {
			try withInstallLease(at: installDirectory) { lease in
				let state = try #require(try installer.loadState(from: lease.directory))
				#expect(state.version == "1.2.3")
				#expect(state.basis == "fixture-manifest.json")
				#expect(state.source == "fixture-source")
				#expect(state.files?.map(\.path) == ["Arknights.exe"])
			}
		}
		for _ in 0..<10 where onboarding.isPresented {
			onboarding.advance()
		}
		#expect(!onboarding.isPresented, "Onboarding did not complete within ten steps")
		#expect(!onboardingStore.needsOnboarding)
		let completedOnboarding = OnboardingCoordinator(store: onboardingStore, games: [.arknights])
		await completedOnboarding.startIfNeeded(
			isDeveloperMode: false,
			isOnboardingPreview: false,
			gameIsInstalled: true,
			checkForUpdates: { .current },
			checkIntelTranslation: { .available }
		)
		#expect(!completedOnboarding.isPresented)

		let secondResult = try await installer.install(
			configuration: configuration,
			region: .global,
			into: installDirectory,
			progress: { _ in }
		)
		#expect(secondResult.downloadedFiles == 0)
		#expect(secondResult.downloadedBytes == 0)
		await model.arknights.installation.updateInstalledState().value
		#expect(
			model.arknights.installation.isInstalled,
			"The persisted installation must be discoverable after refresh"
		)
		let apiRequests = network.recorder.recordedRequests().filter {
			$0.url?.host == "api-launcher-en.yo-star.com"
		}
		#expect(
			apiRequests.allSatisfy {
				$0.value(forHTTPHeaderField: "Authorization")?.contains(
					#""game_tag":"Arknights_EN""#
				) == true
			}
		)
	}
}
