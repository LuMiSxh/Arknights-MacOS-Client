// SPDX-License-Identifier: MPL-2.0

/// What the installed runtime reports about itself. Settings → Runtime shows it.
package struct InstalledRuntimeDetails: Equatable, Sendable {
	package let version: String
	package let architecture: String
	/// Nil unless the installed archive is the pinned one, which is the only one with known builds.
	package let components: RuntimeComponents?
}
