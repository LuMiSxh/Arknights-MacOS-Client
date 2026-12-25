// SPDX-License-Identifier: MPL-2.0

import Foundation

extension LocalizedStringResource {
	/// Text that only development builds show. It stays out of the translation catalogs.
	package static func developmentOnly(_ text: String) -> Self {
		// No catalog has this table, so every language falls back to `text` unchanged.
		LocalizedStringResource(String.LocalizationValue(text), table: "DevelopmentOnly")
	}
}
