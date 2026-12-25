import Foundation
import Testing
@testable import PoopPal

struct LogEntryTests {
	private let newYear = Date(timeIntervalSince1970: 1_798_761_600) // 2027-01-01 00:00 UTC

	@Test func `the same moment is a different day in another time zone`() throws {
		let newYork = try #require(TimeZone(identifier: "America/New_York"))
		#expect(LocalDay(newYear, in: .gmt).text == "2027-01-01")
		#expect(LocalDay(newYear, in: newYork).text == "2026-12-31")
	}

	@Test func `days step across month and year ends`() throws {
		#expect(try #require(LocalDay("2026-12-31")).adding(days: 1).text == "2027-01-01")
		#expect(try #require(LocalDay("2028-03-01")).adding(days: -1).text == "2028-02-29")
		#expect(try #require(LocalDay("2028-03-01")).days(since: #require(LocalDay("2027-12-31"))) == 61)
	}

	@Test(arguments: ["2026-02-30", "2026-13-01", "today", ""])
	func `invalid days are rejected`(text: String) {
		#expect(LocalDay(text) == nil)
	}

	@Test func `an entry survives encoding`() throws {
		let entry = LogEntry(
			kind: .poop(Poop(shape: .smoothSnake, size: .medium, color: .brown)),
			occurredAt: newYear,
			timeZone: .gmt,
			symptoms: [.straining, .visibleBlood]
		)
		let copy = try JSONDecoder().decode(LogEntry.self, from: JSONEncoder().encode(entry))
		#expect(copy == entry)
	}
}
