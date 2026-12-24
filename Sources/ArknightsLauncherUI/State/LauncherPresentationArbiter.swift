// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsDesignSystem
import Foundation

package enum LauncherPresentationDestination: Equatable, Identifiable {
	case settings
	case devImport
	case update
	case failure(LauncherFailurePresentation)
	case popup

	package var id: String {
		switch self {
		case .settings: "settings"
		case .devImport: "dev-import"
		case .update: "update"
		case .failure(let failure): "failure-\(failure.id.uuidString)"
		case .popup: "popup"
		}
	}

	var priority: Int {
		switch self {
		case .popup: 0
		case .settings: 1
		case .devImport: 2
		case .update: 2
		case .failure: 3
		}
	}
	var isSheet: Bool { self != .update }

	func isSameKind(as other: Self) -> Bool {
		if case .failure = self, case .failure = other { return true }
		return self == other
	}
}

enum LauncherConfirmation: Equatable, Identifiable {
	case rosetta
	case repair(UUID)

	var id: String {
		switch self {
		case .rosetta: "rosetta"
		case .repair(let id): "repair-\(id.uuidString)"
		}
	}
}

/// The one owner of modal presentation. A destination that cannot be shown yet waits here.
struct LauncherPresentationArbiter {
	private(set) var current: LauncherPresentationDestination?
	/// Highest priority first, at most one destination of each kind.
	private var waiting: [LauncherPresentationDestination] = []

	mutating func request(_ destination: LauncherPresentationDestination) {
		// A new value for the same failure (progress, a retryable error) updates the sheet
		// instead of being queued behind itself.
		if destination.id == current?.id {
			current = destination
			return
		}
		guard let current else {
			if waiting.isEmpty {
				self.current = destination
			} else {
				enqueue(destination)
			}
			return
		}
		guard destination.priority > current.priority else {
			enqueue(destination)
			return
		}
		if current.isSheet {
			// The next destination follows SwiftUI's dismissal of this sheet.
			enqueue(destination)
			self.current = nil
		} else {
			// The update overlay reports no dismissal, and the update returns afterwards.
			enqueue(current)
			self.current = destination
		}
	}

	private mutating func enqueue(_ destination: LauncherPresentationDestination) {
		waiting.removeAll { $0.isSameKind(as: destination) }
		let index = waiting.firstIndex { $0.priority < destination.priority } ?? waiting.endIndex
		waiting.insert(destination, at: index)
	}

	mutating func dismissCurrent() {
		current = nil
	}

	/// Whether `destination` is the presented destination or waits to be.
	func presents(_ destination: LauncherPresentationDestination) -> Bool {
		current == destination || waiting.contains(destination)
	}

	mutating func didDismiss() {
		guard current == nil, !waiting.isEmpty else { return }
		current = waiting.removeFirst()
	}

	/// Drops a destination that ended on its own, whether it is shown or waiting.
	mutating func withdraw(_ destination: LauncherPresentationDestination) {
		waiting.removeAll { $0 == destination }
		guard current == destination else { return }
		current = nil
		didDismiss()
	}

	mutating func removeFailures() {
		removeFailures { _ in true }
	}

	private mutating func removeFailures(
		where matches: (LauncherFailurePresentation) -> Bool
	) {
		if case .failure(let failure) = current, matches(failure) { current = nil }
		waiting.removeAll {
			if case .failure(let failure) = $0 { matches(failure) } else { false }
		}
	}

	/// True when a failure must not present its own sheet. Onboarding owns the Rosetta
	/// failure presentation while it runs, so a second sheet would fight it.
	func suppressesFailure(
		_ failure: LauncherFailurePresentation?, isOnboardingPresented: Bool
	) -> Bool {
		isOnboardingPresented && failure?.isShownInSetup == true
	}

	mutating func removeRosettaPreflightFailures() {
		removeFailures { $0.context.operation == .intelTranslationPreflight }
	}

	func blockingDestination(hasPendingPopup: Bool) -> LauncherPresentationDestination? {
		current ?? (hasPendingPopup ? .popup : nil)
	}

	func showsOnboarding(isOnboardingPresented: Bool) -> Bool {
		isOnboardingPresented && current == nil
	}

	// Pending popups wait until setup ends; letting either side hide the other left neither visible.
	func sheetDestination(
		isOnboardingPresented: Bool, isUpdatePresented: Bool, hasPendingPopup: Bool
	) -> LauncherPresentationDestination? {
		if let current, current.isSheet { return current }
		guard current == nil, waiting.isEmpty, !isOnboardingPresented, !isUpdatePresented,
			hasPendingPopup
		else { return nil }
		return .popup
	}
}
