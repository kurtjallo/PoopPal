import Foundation
import Testing
@testable import PoopPal

private func at(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }
private func day(_ text: String) -> LocalDay { LocalDay(text)! }

private func log(_ time: String, in timeZone: TimeZone = .gmt, checkIn: Bool = false) -> LogEntry {
	LogEntry(
		kind: checkIn ? .checkIn : .poop(Poop(shape: .smoothSnake, size: .medium, color: .brown)),
		occurredAt: at(time),
		timeZone: timeZone,
		symptoms: checkIn ? [.fever] : []
	)
}

struct HistoryCalendarTests {
	private let tokyo = TimeZone(identifier: "Asia/Tokyo")!
	private let losAngeles = TimeZone(identifier: "America/Los_Angeles")!

	@Test func `logs are grouped by day, newest first`() {
		let (early, late) = (log("2026-12-24T00:00:00Z"), log("2026-12-24T23:59:59Z", checkIn: true))
		let calendar = HistoryCalendar(entries: [early, late], now: at("2026-12-25T12:00:00Z"), timeZone: .gmt)
		#expect(calendar.entries(on: day("2026-12-24")) == [late, early])
		#expect(calendar.entries(on: day("2026-12-25")).isEmpty)
	}

	@Test func `travel does not move an old log`() {
		// 9:00 on December 25 in Tokyo is still December 24 in Los Angeles.
		let entry = log("2026-12-25T00:00:00Z", in: tokyo)
		let calendar = HistoryCalendar(entries: [entry], now: at("2026-12-25T02:00:00Z"), timeZone: losAngeles)
		#expect(calendar.today == day("2026-12-24"))
		#expect(calendar.entries(on: day("2026-12-25")) == [entry])
		#expect(calendar.entries(on: day("2026-12-24")).isEmpty)
	}

	@Test func `a future day opens only when it holds a log, and takes no new logs`() {
		let entry = log("2027-01-01T00:00:00Z", in: tokyo)
		let calendar = HistoryCalendar(entries: [entry], now: at("2027-01-01T02:00:00Z"), timeZone: losAngeles)
		#expect(calendar.today == day("2026-12-31"))
		#expect(calendar.canOpen(day("2027-01-01")))
		#expect(!calendar.canAdd(on: day("2027-01-01")))
		#expect(!calendar.canOpen(day("2027-01-02")))
		#expect(calendar.canAdd(on: day("2026-12-31")))
		#expect(calendar.lastMonth == HistoryMonth(containing: day("2027-01-15")))
	}

	@Test func `after the only log on a future day is deleted, today and its month show again`() {
		let newYear = day("2027-01-01")
		let january = HistoryMonth(containing: newYear)
		let now = at("2027-01-01T02:00:00Z")
		let before = HistoryCalendar(entries: [log("2027-01-01T00:00:00Z", in: tokyo)], now: now, timeZone: losAngeles)
		#expect(before.shownDay(newYear) == newYear)
		#expect(before.shownMonth(january, for: newYear) == january)

		let after = HistoryCalendar(entries: [], now: now, timeZone: losAngeles)
		#expect(after.shownDay(newYear) == after.today)
		#expect(after.shownMonth(january, for: after.today) == HistoryMonth(containing: day("2026-12-31")))
	}

	@Test func `an empty log ends at this month`() {
		let calendar = HistoryCalendar(entries: [], now: at("2026-12-24T12:00:00Z"), timeZone: .gmt)
		#expect(calendar.lastMonth == HistoryMonth(containing: day("2026-12-01")))
		#expect(calendar.canOpen(day("2020-01-01")))
	}

	@Test func `a month fills whole weeks`() {
		let december = HistoryMonth(containing: day("2026-12-24"))
		// December 1, 2026 is a Tuesday.
		let fromSunday = december.weeks(firstWeekday: 1)
		#expect(fromSunday.count == 5)
		#expect(fromSunday[0] == [nil, nil] + (1...5).map { day("2026-12-0\($0)") })
		#expect(fromSunday[4].compactMap { $0?.day } == [27, 28, 29, 30, 31])
		#expect(december.weeks(firstWeekday: 2)[0][1] == day("2026-12-01"))
		#expect(december.weeks(firstWeekday: 7).allSatisfy { $0.count == 7 })
	}

	@Test func `months step across years and leap days`() {
		let january = HistoryMonth(containing: day("2028-01-31"))
		#expect(january.next.firstDay == day("2028-02-01"))
		#expect(january.previous.firstDay == day("2027-12-01"))
		#expect(january.next.weeks(firstWeekday: 1).joined().compactMap(\.self).count == 29)
		// February 2026 starts on a Sunday and has exactly 4 weeks.
		#expect(HistoryMonth(containing: day("2026-02-10")).weeks(firstWeekday: 1).count == 4)
	}

	@Test func `noon on a past day stays on that day in every time zone`() throws {
		for name in ["Pacific/Kiritimati", "Pacific/Pago_Pago", "America/Sao_Paulo", "Asia/Tokyo"] {
			let timeZone = try #require(TimeZone(identifier: name))
			#expect(LocalDay(day("2026-03-08").noon(in: timeZone), in: timeZone) == day("2026-03-08"))
		}
	}
}
