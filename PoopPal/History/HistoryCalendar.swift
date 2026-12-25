import Foundation

/// Your logs by the day they were saved on. It uses the stored `localDay`, so travel never moves an old log.
nonisolated struct HistoryCalendar: Sendable {
	let today: LocalDay
	private let entriesByDay: [LocalDay: [LogEntry]]

	init(entries: [LogEntry], now: Date, timeZone: TimeZone) {
		today = LocalDay(now, in: timeZone)
		entriesByDay = Dictionary(grouping: entries.sorted { $0.occurredAt > $1.occurredAt }, by: \.localDay)
	}

	/// Newest first.
	func entries(on day: LocalDay) -> [LogEntry] {
		entriesByDay[day, default: []]
	}

	/// After a flight west, a log can be on a day that has not started here. You can still open that day.
	func canOpen(_ day: LocalDay) -> Bool {
		day <= today || entriesByDay[day] != nil
	}

	func canAdd(on day: LocalDay) -> Bool {
		day <= today
	}

	/// The chosen day, or today if you can no longer open it, for example after you delete its only log.
	func shownDay(_ chosen: LocalDay?) -> LocalDay {
		if let chosen, canOpen(chosen) { chosen } else { today }
	}

	func shownMonth(_ chosen: HistoryMonth?, for day: LocalDay) -> HistoryMonth {
		min(chosen ?? HistoryMonth(containing: day), lastMonth)
	}

	var lastMonth: HistoryMonth {
		HistoryMonth(containing: max(today, entriesByDay.keys.max() ?? today))
	}
}

nonisolated struct HistoryMonth: Hashable, Comparable, Sendable {
	let firstDay: LocalDay

	init(containing day: LocalDay) {
		firstDay = day.adding(days: 1 - day.day)
	}

	var previous: HistoryMonth { HistoryMonth(containing: firstDay.adding(days: -1)) }
	var next: HistoryMonth { HistoryMonth(containing: firstDay.adding(days: 31)) }

	/// Rows of 7, with `nil` before the first day and after the last day.
	/// - Parameter firstWeekday: 1 for Sunday to 7 for Saturday, as in `Calendar.firstWeekday`.
	func weeks(firstWeekday: Int) -> [[LocalDay?]] {
		let blanks = (firstDay.weekday - firstWeekday + 7) % 7
		let length = next.firstDay.days(since: firstDay)
		var cells: [LocalDay?] = Array(repeating: nil, count: blanks)
		cells += (0..<length).map { firstDay.adding(days: $0) }
		cells += Array(repeating: nil, count: (7 - cells.count % 7) % 7)
		return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
	}

	static func < (a: HistoryMonth, b: HistoryMonth) -> Bool {
		a.firstDay < b.firstDay
	}
}

nonisolated extension LocalDay {
	/// 1 for Sunday to 7 for Saturday.
	var weekday: Int {
		Self.gregorian.component(.weekday, from: utcNoon)
	}

	/// The time a new log on a past day starts with.
	func noon(in timeZone: TimeZone) -> Date {
		var calendar = Self.gregorian
		calendar.timeZone = timeZone
		return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
	}

	/// Such as "Thursday, December 24".
	var longText: String {
		text(Date.FormatStyle(calendar: Self.gregorian, timeZone: .gmt).weekday(.wide).month(.wide).day())
	}

	/// Such as "December 2026".
	var monthText: String {
		text(Date.FormatStyle(calendar: Self.gregorian, timeZone: .gmt).month(.wide).year())
	}

	/// Such as "December".
	var monthName: String {
		text(Date.FormatStyle(calendar: Self.gregorian, timeZone: .gmt).month(.wide))
	}

	private func text(_ style: Date.FormatStyle) -> String { utcNoon.formatted(style) }

	private var utcNoon: Date { noon(in: .gmt) }

	private static let gregorian = {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = .gmt
		return calendar
	}()
}
