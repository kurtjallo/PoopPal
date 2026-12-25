import Foundation
import Observation

/// Your answer to "Did you log every poop this week?". It lives in memory and only counts on the day you gave it.
@Observable final class LoggedEveryPoopAnswer {
	private var answer: (day: LocalDay, loggedEveryPoop: Bool)?

	func value(on day: LocalDay) -> Bool? {
		answer?.day == day ? answer?.loggedEveryPoop : nil
	}

	func set(_ loggedEveryPoop: Bool, on day: LocalDay) {
		answer = (day, loggedEveryPoop)
	}
}
