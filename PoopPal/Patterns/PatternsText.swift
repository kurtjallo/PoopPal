import Foundation

/// The words on the Patterns screen. They describe the log and never judge it.
nonisolated extension PatternsSummary {
	var headline: String {
		switch rhythm {
		case .needsMorePoops(let count): "Your rhythm shows after \(count) more \(count == 1 ? "poop" : "poops")"
		case .needsMoreDays(let count): "Your rhythm shows after poops on \(count) more \(count == 1 ? "day" : "days")"
		case .every(let gap): "You usually go \(Self.frequency(gap))"
		}
	}

	private static func frequency(_ gap: TimeInterval) -> String {
		let days = gap / 86_400
		if days >= 1.5 { return "about every \(Int(days.rounded())) days" }
		if days > 2.0 / 3 { return "about once a day" }
		let perDay = Int((1 / max(days, 0.01)).rounded())
		return perDay == 2 ? "about twice a day" : "about \(perDay) times a day"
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
