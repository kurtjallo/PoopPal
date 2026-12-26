import Foundation

/// The words about your patterns. They describe the log and never judge it.
nonisolated extension PatternsSummary {
	/// The important words come last, so a screen can show them larger.
	var headlineParts: (lead: String, main: String) {
		switch rhythm {
		case .needsMorePoops(let count): ("Your rhythm shows after", "\(count) more \(count == 1 ? "poop" : "poops")")
		case .needsMoreDays(let count): ("Your rhythm shows after", "poops on \(count) more \(count == 1 ? "day" : "days")")
		case .timesADay(1): ("You usually go", "about once a day")
		case .timesADay(2): ("You usually go", "about twice a day")
		case .timesADay(let count): ("You usually go", "about \(count) times a day")
		case .everyDays(let days): ("You usually go", "about every \(days) days")
		}
	}

	var headline: String { headlineParts.lead + " " + headlineParts.main }

	/// Such as "Shows after a poop on 2 more period days and 1 other day".
	static func periodHint(onPeriod: Int, other: Int) -> String {
		let parts = [
			onPeriod > 0 ? "\(onPeriod) more period \(onPeriod == 1 ? "day" : "days")" : nil,
			other > 0 ? "\(other) other \(other == 1 ? "day" : "days")" : nil,
		].compactMap(\.self)
		return "Shows after a poop on \(parts.joined(separator: " and "))."
	}

	static func poopCount(_ count: Int) -> String {
		count == 1 ? "1 poop" : "\(count) poops"
	}
}

nonisolated extension PatternsSummary.DayGroup {
	/// Poops a day, such as "1.5". Always one digit, rounded half up, so the web app shows the same.
	var average: String {
		let tenths = (poops * 20 + days) / (days * 2)
		return "\(tenths / 10).\(tenths % 10)"
	}
}

nonisolated extension LocalDay {
	/// For example "Dec 24".
	var shortText: String {
		let components = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: .gmt, year: year, month: month, day: day)
		var style = Date.FormatStyle.dateTime.month(.abbreviated).day()
		style.timeZone = .gmt
		return components.date!.formatted(style)
	}
}
