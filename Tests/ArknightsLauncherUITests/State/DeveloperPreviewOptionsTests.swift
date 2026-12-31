// SPDX-License-Identifier: MPL-2.0

import Testing

@testable import ArknightsLauncherUI

#if DEBUG
	struct DeveloperPreviewOptionsTests {
		@Test
		func parsesAStateAndPageAndIgnoresOtherArguments() throws {
			let options = try DeveloperPreviewOptions(arguments: [
				"ArknightsClient", "--developer-preview", "--state=downloading", "--page=about",
				"-AppleLanguages", "(zh-Hans)",
			])

			#expect(options.scenario == .downloading)
			#expect(options.page == .shell(.about))
			#expect(!options.listsOptions)
		}

		@Test @MainActor
		func setupStateOpensSetup() {
			#expect(DeveloperScenario.setup.simulation.onboardingPreview)
		}

		@Test
		func rejectsAnUnknownStateAndNamesTheValidOnes() {
			do {
				_ = try DeveloperPreviewOptions(arguments: ["--state=nonsense"])
				Issue.record("An unknown state must be rejected")
			} catch {
				#expect(
					error.message
						== "Unknown state \"nonsense\". Valid states: ready, install, preparing, downloading, stalled, verifying, paused, game-update, launching, running, failure, runtime-missing, rosetta-missing, setup, announcement, launcher-update."
				)
			}
		}
	}
#endif
