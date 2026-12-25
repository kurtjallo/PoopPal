import Foundation

/// The conditions that the rows of `HealthRule.all` combine.
nonisolated struct HealthFacts: Sendable {
	private static let day: TimeInterval = 24 * 60 * 60

	/// Oldest first. A log dated after `now` counts as recent, so a late clock cannot hide a warning.
	private let entries: [LogEntry]
	private let thisWeek: [LogEntry]
	private let recent: [LogEntry]
	private let recentStart: Date
	private let today: LocalDay
	private let hasFullWeekOfHistory: Bool
	private let loggedEveryPoop: Bool?

	init(_ entries: [LogEntry], now: Date, timeZone: TimeZone, loggedEveryPoop: Bool?) {
		let weekStart = now - 7 * Self.day
		let recentStart = now - 2 * Self.day
		self.recentStart = recentStart
		self.entries = entries.sorted { $0.occurredAt < $1.occurredAt }
		thisWeek = self.entries.filter { $0.occurredAt >= weekStart }
		recent = self.entries.filter { $0.occurredAt >= recentStart }
		today = LocalDay(now, in: timeZone)
		hasFullWeekOfHistory = self.entries.first.map { $0.occurredAt <= weekStart } ?? false
		self.loggedEveryPoop = loggedEveryPoop
	}

	// MARK: Symptoms

	func hasRecent(_ symptoms: Set<Symptom>) -> Bool {
		recent.contains { !$0.symptoms.isDisjoint(with: symptoms) }
	}

	func hasThisWeek(_ symptoms: Set<Symptom>) -> Bool {
		thisWeek.contains { !$0.symptoms.isDisjoint(with: symptoms) }
	}

	// MARK: Blood signs

	var hasUnexplainedBloodSign: Bool {
		thisWeek.contains { $0.hasBloodSign }
	}

	/// Includes colors that still wait for an answer, because an emergency must not wait for one.
	var hasPossibleBlood: Bool {
		hasUnexplainedBloodSign || !unansweredColors.isEmpty
	}

	/// Newest first.
	var unansweredColors: [HealthQuestion] {
		thisWeek.reversed().compactMap { entry in
			ColorQuestion(for: entry).map { .color($0, entryID: entry.id) }
		}
	}

	// MARK: Loose poops

	var hasRecentLoosePoop: Bool {
		recent.contains(where: \.isLoose)
	}

	var hasSixLoosePoopsInADay: Bool {
		let times = entries.filter(\.isLoose).map(\.occurredAt)
		return zip(times, times.dropFirst(5)).contains { first, sixth in
			sixth >= recentStart && sixth.timeIntervalSince(first) <= Self.day
		}
	}

	/// The third day is today or yesterday, so the advice does not vanish at midnight.
	var hasLoosePoopsThreeDaysInARow: Bool {
		let days = Set(entries.filter(\.isLoose).map(\.localDay))
		let yesterday = today.adding(days: -1)
		return days.contains { day in
			day >= yesterday && days.contains(day.adding(days: -1)) && days.contains(day.adding(days: -2))
		}
	}

	// MARK: Constipation

	func isMostlyHard(atLeast minimum: Int) -> Bool {
		let hard = thisWeek.count(where: \.isHard)
		return hard >= minimum && hard * 2 > thisWeek.count { $0.poop != nil }
	}

	var hasConfirmedFewPoops: Bool {
		hasFewPoops && loggedEveryPoop == true
	}

	var needsLoggedEveryPoopAnswer: Bool {
		hasFewPoops && loggedEveryPoop == nil && !isMostlyHard(atLeast: 2)
	}

	private var hasFewPoops: Bool {
		hasFullWeekOfHistory && thisWeek.count { $0.poop != nil } < 3
	}

	// MARK: Color

	/// Looks at the latest stretch without a brown poop. A gap of more than 3 days starts a new stretch.
	var hasUnusualColorForMoreThanThreeDays: Bool {
		var firstDay: LocalDay?
		var lastDay = today
		for entry in entries.reversed() {
			guard let poop = entry.poop, !entry.hasExplainedColor else { continue }
			guard poop.color != .brown, entry.localDay.adding(days: 3) >= firstDay ?? today else { break }
			if firstDay == nil { lastDay = entry.localDay }
			firstDay = entry.localDay
		}
		guard let firstDay else { return false }
		return firstDay.adding(days: 3) <= lastDay
	}
}

nonisolated extension LogEntry {
	var isLoose: Bool {
		poop?.shape == .mushy || poop?.shape == .liquid
	}

	var isHard: Bool {
		poop?.shape == .pebbles || poop?.shape == .lumpyLog
	}

	/// A logged symptom, or a red or black color with the answer "I don't know".
	var hasBloodSign: Bool {
		hasLoggedBloodSign || ((poop?.color == .red || poop?.color == .black) && poop?.colorCause == .unknown)
	}

	var hasExplainedColor: Bool {
		(poop?.colorCause == .food || poop?.colorCause == .medicine) && !hasLoggedBloodSign
	}

	var hasLoggedBloodSign: Bool {
		symptoms.contains(.visibleBlood) || symptoms.contains(.tarry)
	}
}
