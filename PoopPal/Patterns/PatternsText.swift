import Foundation

/// The words on the Patterns screen. They describe the log and never judge it.
nonisolated extension PatternsSummary {
	var headline: String {
		switch rhythm {
		case .needsMorePoops(let count): "Your rhythm shows after \(count) more \(count == 1 ? "poop" : "poops")"
		case .needsMoreDays(let count): "Your rhythm shows after poops on \(count) more \(count == 1 ? "day" : "days")"
		case .timesADay(1): "You usually go about once a day"
		case .timesADay(2): "You usually go about twice a day"
		case .timesADay(let count): "You usually go about \(count) times a day"
		case .everyDays(let days): "You usually go about every \(days) days"
		}
	}

	static func poopCount(_ count: Int) -> String {
		count == 1 ? "1 poop" : "\(count) poops"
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
