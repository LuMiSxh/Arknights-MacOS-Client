// SPDX-License-Identifier: MPL-2.0

import Foundation

/// A server group whose daily reset happens at 04:00 in its fixed server time zone.
package protocol DailyResetSource {
	var serverTimeZone: TimeZone { get }
}

extension DailyResetSource {
	/// The first 04:00 server reset strictly after `date`.
	package func dailyReset(after date: Date) -> Date {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = serverTimeZone
		var components = calendar.dateComponents([.year, .month, .day], from: date)
		components.hour = 4
		components.minute = 0
		components.second = 0
		guard let todayReset = calendar.date(from: components) else { return date }
		guard todayReset > date else {
			return calendar.date(byAdding: .day, value: 1, to: todayReset) ?? todayReset
		}
		return todayReset
	}
}
