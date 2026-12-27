// SPDX-License-Identifier: MPL-2.0

import ArknightsCore

/// One installed runtime's `RUNTIME.json`: its identity and nothing else. Launcher 1.0.x wrote a
/// superset of these keys, so the same decoder reads its installs. The lane is explicit: a
/// missing or unknown `architecture` is rejected, never inferred.
struct RuntimeManifest: Codable, Sendable, Equatable {
	struct Runtime: Codable, Sendable, Equatable {
		let version: String
		let sha256: String
	}

	let architecture: RuntimeLane
	let runtime: Runtime

	/// The prefix stores this value, and a different one replays the whole prefix setup.
	var revision: String {
		"\(runtime.sha256)-prefix-\(AppConstants.Runtime.prefixRevision)"
	}
}
