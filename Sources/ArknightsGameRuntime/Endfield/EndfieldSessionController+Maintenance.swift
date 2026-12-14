// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

extension EndfieldSessionController {
	package func forcePrefixMigration() {
		guard lifecycle.activity == .idle else { return }
		let prefix = paths.endfieldWinePrefix(for: serverProvider(), lane: .arm)
		do {
			try RuntimeMigrationStore().reset(prefixDirectory: prefix)
			lifecycle.setStatus(.winePrefixResetScheduled)
			log.info(.prefix, "endfield-migration-reset")
		} catch {
			lifecycle.show(error)
		}
	}

	package func deleteWinePrefix() {
		guard lifecycle.activity == .idle else { return }
		let prefix = paths.endfieldWinePrefix(for: serverProvider(), lane: .arm)
		guard FileManager.default.fileExists(atPath: prefix.path) else { return }
		guard let lease = lifecycle.begin(.maintaining(.deletingWinePrefix)) else { return }
		lifecycle.setStatus(.deletingWinePrefix)
		Task { [weak self] in
			guard let self else { return }
			do {
				try await GameSessionController.removeWinePrefix(at: prefix)
				lifecycle.end(lease)
				lifecycle.setStatus(.winePrefixDeleted)
				log.info(.prefix, "endfield-prefix-deleted")
			} catch {
				lifecycle.end(lease)
				lifecycle.show(error)
			}
		}
	}
}
