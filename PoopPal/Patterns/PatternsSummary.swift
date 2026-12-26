import Foundation

/// What your log shows, worked out for one moment in one time zone. Check-ins are never counted as poops.
nonisolated struct PatternsSummary: Equatable, Sendable {
	static let poopsForRhythm = 10
	private static let daysForRhythm = 4
	private static let recentDays = 14
	private static let daysForComparison = 3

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

	/// Days on your period next to your other days. Only days with a poop count, because an empty day can be a missing log.
	enum PeriodComparison: Equatable, Sendable {
		case needsMoreDays(onPeriod: Int, other: Int)
		case ready(onPeriod: DayGroup, other: DayGroup)
	}

	struct DayGroup: Equatable, Sendable {
		let days: Int
		let poops: Int
		let commonShape: StoolShape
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
	/// Nil if no log of the last 90 days has "On my period".
	let period: PeriodComparison?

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

		let comparisonStart = lastDay.adding(days: -89)
		period = Self.compare(past.filter { $0.localDay >= comparisonStart })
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

	/// One log with "On my period" is enough for its whole day.
	private static func compare(_ entries: [LogEntry]) -> PeriodComparison? {
		let periodDays = Set(entries.filter(\.isOnPeriod).map(\.localDay))
		if periodDays.isEmpty { return nil }
		let poops = entries.filter { $0.poop != nil }
		func group(_ poops: [LogEntry]) -> DayGroup? {
			guard let shape = tally(poops.compactMap(\.poop?.shape)).first?.choice else { return nil }
			return DayGroup(days: Set(poops.map(\.localDay)).count, poops: poops.count, commonShape: shape)
		}
		let onPeriod = group(poops.filter { periodDays.contains($0.localDay) })
		let other = group(poops.filter { !periodDays.contains($0.localDay) })
		if let onPeriod, let other, min(onPeriod.days, other.days) >= daysForComparison {
			return .ready(onPeriod: onPeriod, other: other)
		}
		return .needsMoreDays(
			onPeriod: max(0, daysForComparison - (onPeriod?.days ?? 0)), other: max(0, daysForComparison - (other?.days ?? 0))
		)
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
