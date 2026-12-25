import Foundation

/// What your log shows, worked out for one moment in one time zone. Check-ins are never counted as poops.
nonisolated struct PatternsSummary: Equatable, Sendable {
	static let poopsForRhythm = 10
	private static let daysForRhythm = 4
	private static let recentDays = 14

	enum Rhythm: Equatable, Sendable {
		case needsMorePoops(Int)
		/// There are enough poops, but on too few days. One busy day says little about what is usual.
		case needsMoreDays(Int)
		case timesADay(Int)
		/// Always 2 or more.
		case everyDays(Int)
	}

	struct Period: Equatable, Sendable {
		let firstDay: LocalDay
		/// `nil` means the whole period is before your first log. Zero means you logged no poop in it.
		let poops: Int?
	}

	struct Tally<Choice: Hashable & Sendable>: Equatable, Sendable {
		let choice: Choice
		let poops: Int
	}

	let rhythm: Rhythm
	/// 14 days, oldest first.
	let days: [Period]
	/// 12 blocks of 7 days that end today, oldest first. Calendar weeks would make the current week look low.
	let weeks: [Period]
	private let lastDay: LocalDay
	private let today: LocalDay
	/// From the last 30 days, most common first. Choices you did not log are left out.
	let shapes: [Tally<StoolShape>]
	let sizes: [Tally<StoolSize>]
	let colors: [Tally<StoolColor>]

	init(entries: [LogEntry], now: Date, timeZone: TimeZone) {
		let past = entries.filter { $0.occurredAt <= now }
		let poops = past.filter { $0.poop != nil }.sorted { $0.occurredAt < $1.occurredAt }
		rhythm = Self.rhythm(of: poops)

		// After a flight west, your newest log can be on a later calendar day than today.
		let today = LocalDay(now, in: timeZone)
		let lastDay = max(today, past.map(\.localDay).max() ?? today)
		(self.today, self.lastDay) = (today, lastDay)
		let firstLog = past.map(\.localDay).min()
		let poopsByDay = Dictionary(grouping: poops, by: \.localDay).mapValues(\.count)

		func periods(_ count: Int, ofDays length: Int) -> [Period] {
			(0..<count).reversed().map { periodsAgo in
				let end = lastDay.adding(days: -periodsAgo * length)
				let start = end.adding(days: 1 - length)
				guard let firstLog, firstLog <= end else { return Period(firstDay: start, poops: nil) }
				let total = (0..<length).reduce(0) { $0 + poopsByDay[start.adding(days: $1), default: 0] }
				return Period(firstDay: start, poops: total)
			}
		}
		days = periods(14, ofDays: 1)
		weeks = periods(12, ofDays: 7)

		let monthStart = lastDay.adding(days: -29)
		let month = poops.filter { $0.localDay >= monthStart }.compactMap(\.poop)
		shapes = Self.tally(month.map(\.shape))
		sizes = Self.tally(month.map(\.size))
		colors = Self.tally(month.map(\.color))
	}

	/// The day at the right end of both charts.
	var lastDayText: String {
		lastDay == today ? "Today" : lastDay.shortText
	}

	/// Uses the last days that have a poop, and medians, so one busy day or one long break does not decide it.
	///
	/// Days without a poop count only through the time between days, because the app cannot know
	/// if an empty day was a missing log.
	private static func rhythm(of poops: [LogEntry]) -> Rhythm {
		guard poops.count >= poopsForRhythm else { return .needsMorePoops(poopsForRhythm - poops.count) }
		let days = Dictionary(grouping: poops, by: \.localDay).mapValues(\.count)
			.sorted { $0.key < $1.key }
			.suffix(recentDays)
		guard days.count >= daysForRhythm else { return .needsMoreDays(daysForRhythm - days.count) }

		let daysBetween = median(zip(days, days.dropFirst()).map { $1.key.days(since: $0.key) })
		return daysBetween > 1 ? .everyDays(daysBetween) : .timesADay(median(days.map(\.value)))
	}

	/// Rounded to a whole number, with halves rounded up.
	private static func median(_ values: [Int]) -> Int {
		let sorted = values.sorted()
		return (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2] + 1) / 2
	}

	/// Equal counts keep the order of the log questions.
	private static func tally<Choice: CaseIterable & Hashable & Sendable>(_ choices: [Choice]) -> [Tally<Choice>] {
		let counts = Dictionary(grouping: choices, by: \.self).mapValues(\.count)
		return Choice.allCases.enumerated()
			.compactMap { order, choice in counts[choice].map { (order, Tally(choice: choice, poops: $0)) } }
			.sorted { ($1.1.poops, $0.0) < ($0.1.poops, $1.0) }
			.map(\.1)
	}
}
