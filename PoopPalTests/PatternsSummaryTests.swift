import Accessibility
import Foundation
import Testing
@testable import PoopPal

struct PatternsSummaryTests {
	private let now = Date(timeIntervalSince1970: 1_798_804_800) // 2027-01-01 12:00 UTC
	private let hour = 3_600.0
	private let day = 86_400.0

	private func poop(
		_ date: Date,
		shape: StoolShape = .smoothSnake,
		size: StoolSize = .medium,
		color: StoolColor = .brown,
		in timeZone: TimeZone = .gmt
	) -> LogEntry {
		LogEntry(kind: .poop(Poop(shape: shape, size: size, color: color)), occurredAt: date, timeZone: timeZone)
	}

	private func summary(_ entries: [LogEntry], at date: Date? = nil, in timeZone: TimeZone = .gmt) -> PatternsSummary {
		PatternsSummary(entries: entries, now: date ?? now, timeZone: timeZone)
	}

	/// One poop at each of these hours, on each of the last `days` days before today.
	private func daily(at hours: [Double], days: Int) -> [LogEntry] {
		let midnight = now - 12 * hour
		return (1...days).flatMap { ago in hours.map { poop(midnight - Double(ago) * day + $0 * hour) } }
	}

	@Test func `an empty log has no data`() {
		let result = summary([])
		#expect(result.rhythm == .needsMorePoops(10))
		#expect(result.days.count == 14)
		#expect(result.weeks.count == 12)
		#expect((result.days + result.weeks).allSatisfy { $0.poops == nil })
		#expect(result.shapes.isEmpty && result.sizes.isEmpty && result.colors.isEmpty)
	}

	@Test func `the rhythm appears at the tenth poop`() {
		let entries = daily(at: [8], days: 10)
		#expect(summary(Array(entries.prefix(9))).headline == "Your rhythm shows after 1 more poop")
		#expect(summary(entries).rhythm == .timesADay(1))
		#expect(summary(entries.shuffled()).headline == "You usually go about once a day")
	}

	@Test func `check-ins are not poops`() {
		let checkIns = (0..<20).map { LogEntry(kind: .checkIn, occurredAt: now - Double($0) * day, timeZone: .gmt) }
		let result = summary(checkIns + [poop(now)])
		#expect(result.rhythm == .needsMorePoops(9))
		#expect(result.days.map(\.poops) == Array(repeating: 0, count: 13) + [1])
		#expect(result.shapes == [.init(choice: .smoothSnake, poops: 1)])
	}

	@Test(arguments: [
		([8], "about once a day"),
		([8, 8.5], "about twice a day"),
		([8, 12, 18], "about 3 times a day"),
	] as [([Double], String)])
	func `several poops on one day count toward the daily rhythm`(hours: [Double], expected: String) {
		// Both an odd and an even number of days, because the median treats them differently.
		for days in [10, 11] {
			#expect(summary(daily(at: hours, days: days)).headline == "You usually go \(expected)")
		}
	}

	@Test func `a slow rhythm is told in days`() {
		let entries = (0..<10).map { poop(now - Double($0) * 3 * day) }
		#expect(summary(entries).headline == "You usually go about every 3 days")
	}

	@Test func `one busy day is not a rhythm`() {
		let busyDay = (0..<10).map { poop(now - 3 * day - Double($0) * hour) }
		let threeDays = busyDay + [poop(now - 2 * day), poop(now - day)]
		#expect(summary(busyDay).headline == "Your rhythm shows after poops on 3 more days")
		#expect(summary(threeDays).headline == "Your rhythm shows after poops on 1 more day")
	}

	@Test(arguments: 0..<4)
	func `one busy day does not change the rhythm, whichever day it is`(busyDay: Int) {
		let morning = now - 4 * hour
		let daily = (0..<4).map { poop(morning - Double($0) * day) }
		let extra = [1, 2, 3, 4, 5, 6, 13].map { poop(morning - Double(busyDay) * day + $0 * hour) }
		#expect(summary(daily + extra, at: now + 11 * hour).rhythm == .timesADay(1))
	}

	@Test func `a very fast rhythm still shows`() {
		let entries = (0..<4).flatMap { ago in (0..<12).map { poop(now - Double(ago) * day - Double($0) * hour) } }
		#expect(summary(entries).headline == "You usually go about 12 times a day")
	}

	@Test func `a long break does not change the rhythm`() {
		let beforeBreak = (0..<5).map { poop(now - Double(200 + $0) * day) }
		let afterBreak = (0..<5).map { poop(now - Double($0) * day) }
		let result = summary(beforeBreak + afterBreak)
		#expect(result.rhythm == .timesADay(1))
		#expect(result.weeks.map(\.poops) == Array(repeating: 0, count: 11) + [5])
	}

	@Test func `only recent poops set the rhythm`() {
		let recent = (0..<30).map { poop(now - Double($0) * day) }
		let older = (1...100).map { poop(now - 30 * day - Double($0) * 4 * day) }
		#expect(summary(recent + older).rhythm == .timesADay(1))
	}

	@Test func `days before the first log are not zero`() {
		let result = summary([poop(now - 3 * day), poop(now - day), poop(now - day - hour)])
		#expect(result.days.map(\.poops) == Array(repeating: nil, count: 10) + [1, 0, 2, 0])
		#expect(result.days.first?.firstDay.text == "2026-12-19")
		#expect(result.days.last?.firstDay.text == "2027-01-01")
		#expect(result.weeks.map(\.poops) == Array(repeating: nil, count: 11) + [3])
		#expect(result.weeks.last?.firstDay.text == "2026-12-26")
	}

	@Test func `midnight separates days`() {
		let midnight = now - 12 * hour
		let result = summary([poop(midnight - 1), poop(midnight)], at: midnight)
		#expect(result.days.suffix(3).map(\.poops) == [nil, 1, 1])
	}

	@Test func `poops stay on the day where you were`() throws {
		let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
		let losAngeles = try #require(TimeZone(identifier: "America/Los_Angeles"))
		let flight = now + 4 * hour // January 2 in Tokyo, January 1 in Los Angeles
		let entries = [poop(flight - day, in: tokyo), poop(flight, in: tokyo)]
		let result = summary(entries, at: flight + hour, in: losAngeles)
		#expect(result.days.last?.firstDay.text == "2027-01-02")
		#expect(result.days.suffix(3).map(\.poops) == [nil, 1, 1])
		#expect(result.lastDayText == LocalDay(flight, in: tokyo).shortText)
		#expect(summary(entries, at: flight + hour, in: tokyo).lastDayText == "Today")
	}

	@Test func `a trip across the world does not change the rhythm`() throws {
		let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
		let losAngeles = try #require(TimeZone(identifier: "America/Los_Angeles"))
		let entries = (0..<12).map { poop(now - Double($0) * day, in: $0 < 6 ? losAngeles : tokyo) }
		#expect(summary(entries).rhythm == .timesADay(1))
	}

	@Test func `future logs are ignored`() {
		let result = summary([poop(now), poop(now + 5 * day)])
		#expect(result.rhythm == .needsMorePoops(9))
		#expect(result.days.last == .init(firstDay: LocalDay(now, in: .gmt), poops: 1))
	}

	@Test func `common choices cover 30 days, most common first`() {
		let result = summary([
			poop(now, shape: .mushy, size: .large, color: .green),
			poop(now - day, shape: .mushy, size: .small),
			poop(now - 29 * day, shape: .pebbles, size: .large),
			poop(now - 30 * day, shape: .liquid, size: .medium, color: .red),
		])
		#expect(result.shapes == [.init(choice: .mushy, poops: 2), .init(choice: .pebbles, poops: 1)])
		#expect(result.sizes == [.init(choice: .large, poops: 2), .init(choice: .small, poops: 1)])
		#expect(result.colors == [.init(choice: .brown, poops: 2), .init(choice: .green, poops: 1)])
	}

	@Test func `equal counts keep the question order`() {
		let result = summary([poop(now, size: .large), poop(now, size: .small), poop(now, size: .medium)])
		#expect(result.sizes.map(\.choice) == [.small, .medium, .large])
	}

	/// One poop on each of these days, counted back from now.
	private func poops(_ daysAgo: [Int], _ shape: StoolShape, onPeriod: Bool) -> [LogEntry] {
		daysAgo.map { ago in
			var entry = poop(now - Double(ago) * day, shape: shape)
			entry.isOnPeriod = onPeriod
			return entry
		}
	}

	@Test func `a log without a period day has no comparison`() {
		#expect(summary(daily(at: [8], days: 20)).period == nil)
	}

	@Test func `period days are compared with other days`() throws {
		let entries = poops([1, 2, 3], .mushy, onPeriod: true) + poops([1, 2], .mushy, onPeriod: false)
			+ poops([10, 11, 12, 13], .smoothSnake, onPeriod: false)
		let result = try #require(summary(entries).period)
		// A second poop on a period day belongs to the period, even without the switch.
		#expect(result == .ready(
			onPeriod: .init(days: 3, poops: 5, commonShape: .mushy), other: .init(days: 4, poops: 4, commonShape: .smoothSnake)
		))
		guard case .ready(let onPeriod, let other) = result else { return }
		#expect(onPeriod.average == "1.7")
		#expect(other.average == "1.0")
	}

	@Test func `a check-in marks its day, and does not count as a poop`() {
		let checkIn = LogEntry(kind: .checkIn, occurredAt: now - day, timeZone: .gmt, isOnPeriod: true)
		let entries = [checkIn] + poops([1, 2, 3, 4], .mushy, onPeriod: false)
		#expect(summary(entries).period == .needsMoreDays(onPeriod: 2, other: 0))
		#expect(summary([checkIn]).period == .needsMoreDays(onPeriod: 3, other: 3))
	}

	@Test func `period logs older than 90 days do not count`() {
		#expect(summary(poops([90], .mushy, onPeriod: true)).period == nil)
		#expect(summary(poops([89], .mushy, onPeriod: true)).period == .needsMoreDays(onPeriod: 2, other: 3))
	}

	@Test func `the hint names only the days that are missing`() {
		#expect(PatternsSummary.periodHint(onPeriod: 1, other: 3) == "Shows after a poop on 1 more period day and 3 other days.")
		#expect(PatternsSummary.periodHint(onPeriod: 2, other: 0) == "Shows after a poop on 2 more period days.")
	}

	@Test func `VoiceOver tells an empty day from a day before the first log`() throws {
		let result = summary([poop(now - 3 * day), poop(now - day), poop(now - day - hour)])
		let chart = FrequencyDescriptor(periods: result.days, title: "Poops per day").makeChartDescriptor()
		#expect(chart.summary == "3 poops since \(result.days[10].firstDay.shortText). The highest bar is 2.")
		let points = try #require(chart.series.first?.dataPoints)
		#expect(points.map { $0.yValue?.__number } == Array(repeating: nil, count: 10) + [1, 0, 2, 0])
		#expect(points[9].label == "Before your first log")
		#expect(points[11].label == nil)
	}
}
