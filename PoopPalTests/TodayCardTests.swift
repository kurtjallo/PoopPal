import Foundation
import Testing
@testable import PoopPal

private func at(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }

private func poop(_ time: String, in timeZone: TimeZone = .gmt) -> LogEntry {
	LogEntry(
		kind: .poop(Poop(shape: .smoothSnake, size: .medium, color: .brown)),
		occurredAt: at(time),
		timeZone: timeZone
	)
}

private func card(_ entries: [LogEntry], now: String, in timeZone: TimeZone = .gmt, notYet: String = "") -> TodayCard {
	TodayCard(entries: entries, now: at(now), timeZone: timeZone, notYetDay: LocalDay(notYet))
}

struct TodayCardTests {
	private let tokyo = TimeZone(identifier: "Asia/Tokyo")!
	private let losAngeles = TimeZone(identifier: "America/Los_Angeles")!

	@Test func `asks until something is logged`() {
		#expect(card([], now: "2026-12-24T12:00:00Z") == .question)
		let checkIn = LogEntry(kind: .checkIn, occurredAt: at("2026-12-24T11:00:00Z"), timeZone: .gmt, symptoms: [.fever])
		#expect(card([checkIn], now: "2026-12-24T12:00:00Z") == .question)
	}

	@Test func `shows today's poops, newest first`() {
		let (early, late) = (poop("2026-12-24T08:05:00Z"), poop("2026-12-24T14:30:00Z"))
		let yesterday = poop("2026-12-23T23:59:59Z")
		#expect(card([yesterday, early, late], now: "2026-12-24T15:00:00Z") == .poops([late, early]))
	}

	@Test func `starts again at midnight`() {
		let entries = [poop("2026-12-24T00:00:00Z")]
		#expect(card(entries, now: "2026-12-24T23:59:59Z") == .poops(entries))
		#expect(card(entries, now: "2026-12-25T00:00:00Z") == .question)
	}

	@Test func `not yet closes the question for one day only`() {
		#expect(card([], now: "2026-12-24T23:59:59Z", notYet: "2026-12-24") == .notYet)
		#expect(card([], now: "2026-12-25T00:00:00Z", notYet: "2026-12-24") == .question)
		let entry = poop("2026-12-24T09:00:00Z")
		#expect(card([entry], now: "2026-12-24T10:00:00Z", notYet: "2026-12-24") == .poops([entry]))
	}

	@Test func `a time zone change moves the start of today`() {
		// 9:00 on December 25 in Tokyo is 16:00 on December 24 in Los Angeles.
		let entry = poop("2026-12-25T00:00:00Z", in: tokyo)
		#expect(card([entry], now: "2026-12-25T02:00:00Z", in: tokyo) == .poops([entry]))
		#expect(card([entry], now: "2026-12-25T02:00:00Z", in: losAngeles) == .poops([entry]))
		// The next day in Los Angeles is December 25, the day stored in the log. It is still yesterday's poop.
		#expect(entry.localDay.text == "2026-12-25")
		#expect(card([entry], now: "2026-12-25T18:00:00Z", in: losAngeles) == .question)
	}

	@Test func `the answer about missing logs counts for one day`() {
		let answer = LoggedEveryPoopAnswer()
		let day = LocalDay("2026-12-24")!
		#expect(answer.value(on: day) == nil)
		answer.set(false, on: day)
		#expect(answer.value(on: day) == false)
		#expect(answer.value(on: day.adding(days: 1)) == nil)
	}
}
