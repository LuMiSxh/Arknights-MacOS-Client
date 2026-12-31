// SPDX-License-Identifier: MPL-2.0

#if DEBUG
	/// The `just preview` options. Parsing is pure: the entry point decides what to print and when to exit.
	nonisolated package struct DeveloperPreviewOptions: Equatable {
		var scenario: DeveloperScenario?
		var page: SettingsSection?
		package var listsOptions = false

		/// Reads `--state=NAME`, `--page=NAME`, and `--list`. Other arguments pass through, because AppKit reads some of them.
		package init(arguments: [String]) throws(DeveloperPreviewOptionsError) {
			for argument in arguments {
				if argument == "--list" {
					listsOptions = true
				} else if argument == "--state" || argument == "--page" {
					throw .missingValue(argument)
				} else if let name = Self.value(of: "--state", in: argument) {
					guard let scenario = DeveloperScenario(rawValue: name) else {
						throw .unknownState(name)
					}
					self.scenario = scenario
				} else if let name = Self.value(of: "--page", in: argument) {
					guard let section = Self.pages.first(where: { Self.pageName($0) == name })
					else {
						throw .unknownPage(name)
					}
					page = section
				}
			}
		}

		/// The text `--list` prints: a label for each group, then one name per line.
		package static var listing: String {
			let lines =
				["States:"] + DeveloperScenario.allCases.map(\.rawValue) + ["Pages:"] + pageNames
			return lines.map { $0 + "\n" }.joined()
		}

		/// The page names, taken from the Settings rail so no second list exists.
		static var pageNames: [String] { pages.map(pageName) }

		/// The Settings rail in display order, including the developer page.
		private static var pages: [SettingsSection] {
			SettingsSection.rail(isDeveloperMode: true)
		}

		/// The case name of the page enum, such as `about` or `game`.
		private static func pageName(_ section: SettingsSection) -> String {
			guard let page = Mirror(reflecting: section).children.first?.value else {
				preconditionFailure("A SettingsSection case carries its page enum")
			}
			return String(describing: page)
		}

		private static func value(of option: String, in argument: String) -> String? {
			let prefix = option + "="
			guard argument.hasPrefix(prefix) else { return nil }
			return String(argument.dropFirst(prefix.count))
		}
	}

	/// A rejected `just preview` option. `message` names the valid values for the console.
	nonisolated package enum DeveloperPreviewOptionsError: Error, Equatable {
		case unknownState(String)
		case unknownPage(String)
		case missingValue(String)

		package var message: String {
			switch self {
			case .unknownState(let name):
				"Unknown state \"\(name)\". Valid states: \(DeveloperScenario.allCases.map(\.rawValue).joined(separator: ", "))."
			case .unknownPage(let name):
				"Unknown page \"\(name)\". Valid pages: \(DeveloperPreviewOptions.pageNames.joined(separator: ", "))."
			case .missingValue(let option):
				"\(option) needs a value, in the form \(option)=NAME."
			}
		}
	}
#endif
