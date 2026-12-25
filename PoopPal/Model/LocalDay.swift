import Foundation

/// A calendar day without a time zone, stored as `2026-12-24`.
nonisolated struct LocalDay: Hashable, Comparable, Sendable {
	let year: Int
	let month: Int
	let day: Int

	init(_ date: Date, in timeZone: TimeZone) {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = timeZone
		let parts = calendar.dateComponents([.year, .month, .day], from: date)
		(year, month, day) = (parts.year!, parts.month!, parts.day!)
	}

	init?(_ text: String) {
		let parts = text.split(separator: "-").compactMap { Int($0) }
		guard parts.count == 3 else { return nil }
		let components = DateComponents(calendar: Self.utc, year: parts[0], month: parts[1], day: parts[2])
		guard components.isValidDate else { return nil }
		(year, month, day) = (parts[0], parts[1], parts[2])
	}

	var text: String {
		String(format: "%04d-%02d-%02d", year, month, day)
	}

	func adding(days: Int) -> LocalDay {
		let start = Self.utc.date(from: DateComponents(year: year, month: month, day: day))!
		return LocalDay(Self.utc.date(byAdding: .day, value: days, to: start)!, in: .gmt)
	}

	func days(since other: LocalDay) -> Int {
		func date(_ day: LocalDay) -> Date {
			Self.utc.date(from: DateComponents(year: day.year, month: day.month, day: day.day))!
		}
		return Self.utc.dateComponents([.day], from: date(other), to: date(self)).day!
	}

	static func < (a: LocalDay, b: LocalDay) -> Bool {
		(a.year, a.month, a.day) < (b.year, b.month, b.day)
	}

	private static let utc = {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = .gmt
		return calendar
	}()
}

nonisolated extension LocalDay: Codable {
	init(from decoder: any Decoder) throws {
		let container = try decoder.singleValueContainer()
		guard let day = LocalDay(try container.decode(String.self)) else {
			throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a calendar day")
		}
		self = day
	}

	func encode(to encoder: any Encoder) throws {
		var container = encoder.singleValueContainer()
		try container.encode(text)
	}
}
