import Foundation

/// What your log shows, worked out for one moment in one time zone. Check-ins are never counted as poops.
nonisolated struct PatternsSummary: Equatable, Sendable {
	static let poopsForRhythm = 10
	/// Four days give three gaps, so one odd day cannot move the median.
	private static let daysForRhythm = 4
	private static let recentPoops = 30

	enum Rhythm: Equatable, Sendable {
		case needsMorePoops(Int)
		/// There are enough poops, but on too few days. One busy day says little about what is usual.
		case needsMoreDays(Int)
		case every(TimeInterval)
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

	/// The median time between recent poops.
	///
	/// The gaps that end on the same day are averaged first. Without that, someone who goes at 8:00 and 8:30
	/// every day would have a median of either 30 minutes or 23.5 hours, and never the true "twice a day".
	///
	/// A long break in logging stays in the list as one gap. The median keeps one odd gap from moving the result,
	/// and the app cannot know if a break was missing logs or a real wait.
	private static func rhythm(of poops: [LogEntry]) -> Rhythm {
		guard poops.count >= poopsForRhythm else { return .needsMorePoops(poopsForRhythm - poops.count) }

		var visits: [(day: LocalDay, last: Date, poops: Int)] = []
		for poop in poops.suffix(recentPoops) {
			if let current = visits.last, current.day == poop.localDay {
				visits[visits.count - 1] = (current.day, poop.occurredAt, current.poops + 1)
			} else {
				visits.append((poop.localDay, poop.occurredAt, 1))
			}
		}
		guard visits.count >= daysForRhythm else { return .needsMoreDays(daysForRhythm - visits.count) }
		let gaps = zip(visits, visits.dropFirst())
			.map { $1.last.timeIntervalSince($0.last) / Double($1.poops) }
			.sorted()
		return .every((gaps[(gaps.count - 1) / 2] + gaps[gaps.count / 2]) / 2)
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
