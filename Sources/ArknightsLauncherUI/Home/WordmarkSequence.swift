// SPDX-License-Identifier: MPL-2.0

/// Decides how a wordmark that is ready replaces the one on screen.
///
/// Only a server switch morphs, and only once: the text that stands in for a logo fades in, and so
/// does everything that arrives for the server already shown or in an empty place.
nonisolated struct WordmarkSequence<Server: Equatable, Shape: Equatable> {
	enum Step {
		case none, fade, morph
	}

	enum Wordmark {
		case logo(Shape)
		/// The server name in place of a logo that does not load.
		case text(Shape)
		/// An empty place while the logo loads.
		case empty

		var shape: Shape? {
			switch self {
			case .logo(let shape), .text(let shape): shape
			case .empty: nil
			}
		}
	}

	private var server: Server?
	/// Set by a switch, cleared by the first logo that arrives after it.
	private var owesMorph = false

	/// `shown` is the shape on screen, or nil for an empty place. The caller passes it in, because a
	/// change that a newer one replaces never reaches the screen.
	mutating func step(to next: Wordmark, server: Server, from shown: Shape?) -> Step {
		if self.server != server {
			owesMorph = self.server != nil
			self.server = server
		}
		var morphs = false
		if case .logo = next {
			morphs = owesMorph && shown != nil
			owesMorph = false
		}
		guard shown != next.shape else { return .none }
		return morphs ? .morph : .fade
	}
}
