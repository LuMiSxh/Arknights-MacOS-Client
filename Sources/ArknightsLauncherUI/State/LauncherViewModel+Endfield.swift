// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsCustomization
import ArknightsGameInstallation
import Foundation

extension LauncherViewModel {
	func refreshEndfieldBranding() {
		let api = endfieldAPI
		let cache = customization.artworkCache
		let log = self.log
		endfieldBrandingSlot.replace { [weak self] token in
			async let brandingResult: LauncherBranding? = {
				do {
					return try await api.fetchBranding()
				} catch {
					if !(error is CancellationError) {
						log.warning(.customization, "endfield-branding-fetch-failed", error: error)
					}
					return nil
				}
			}()
			async let logoDataResult: Data? = {
				do {
					return try await cache.endfieldLogoData()
				} catch {
					if !(error is CancellationError) {
						log.warning(.customization, "endfield-logo-fetch-failed", error: error)
					}
					return nil
				}
			}()

			let (branding, logoData) = await (brandingResult, logoDataResult)
			if let logoData, let image = NSImage(data: logoData) {
				if let self, self.endfieldBrandingSlot.owns(token), self.activeGame == .endfield {
					self.customization.officialLogo = image
				}
			}
			guard let branding else { return }
			do {
				if let assets = try await cache.endfieldBackground(for: branding) {
					guard let self,
						self.endfieldBrandingSlot.owns(token),
						self.activeGame == .endfield
					else { return }
					self.customization.applyEndfieldOfficialBackground(assets)
				}
			} catch {
				if !(error is CancellationError) {
					log.warning(.customization, "endfield-background-cache-failed", error: error)
				}
			}
		}
	}
}
