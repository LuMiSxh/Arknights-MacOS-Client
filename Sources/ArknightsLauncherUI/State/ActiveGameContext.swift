// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameInstallation
import ArknightsGameRuntime
import Foundation

/// What the shell pages read from and trigger on the active game. Busy state, installed version,
/// and update availability come from `LauncherLifecycleStore`, so they are not repeated here.
/// A page that gets no context has no active game to show.
@MainActor
protocol ActiveGameContext: AnyObject {
	/// Per-tick installer progress. Only a leaf view should read it.
	var downloadProgress: DownloadProgress? { get }
	var publisherName: String { get }
	var publisherContactURL: URL { get }
	func rebuildGameEnvironment()
	func deleteGameEnvironment()
}
