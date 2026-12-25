import Foundation

/// How much one friend can see. Each level includes the levels before it.
nonisolated enum ShareLevel: String, CaseIterable, Codable, Comparable, Sendable {
	case off, yesNo = "yes_no", times, details

	static func < (a: Self, b: Self) -> Bool {
		allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
	}
}

nonisolated struct Friend: Identifiable, Equatable, Sendable {
	/// What a friend lets you see. Someone who paused looks the same as someone who switched you off.
	enum Sharing: Equatable, Sendable {
		case nothing
		case yesNo(poopedToday: Bool)
		/// Oldest first. `last` can be from an earlier day.
		case times([SharedPoop], last: Date?)
	}

	let id: UUID
	let name: String
	/// What you share with them.
	var myLevel: ShareLevel
	let sharing: Sharing
}

nonisolated struct SharedPoop: Equatable, Sendable {
	let date: Date
	/// Only for friends who share details.
	var details: Poop?
}

/// Turns what a friend shares into words. Times are in this phone's time zone.
/// "Today" is the friend's day, so one of today's times can fall on another day here.
nonisolated struct FriendWords {
	var now: Date
	/// When the server gave the answer.
	var loadedAt: Date
	var timeZone: TimeZone
	var locale = Locale.current

	func summary(of sharing: Friend.Sharing) -> String {
		switch sharing {
		case .nothing: "Not sharing"
		case .yesNo(poopedToday: true): isFromToday ? "Pooped today" : "Pooped before the last update"
		case .yesNo(poopedToday: false): nothingLogged
		case .times(let poops, _) where poops.isEmpty: nothingLogged
		case .times(let poops, _): "\(count(of: poops)): \(times(of: poops))"
		}
	}

	/// Such as "2 times", for a page that lists each time below it.
	func count(of poops: [SharedPoop]) -> String { "\(poops.count) \(poops.count == 1 ? "time" : "times")" }

	/// For a card that shows the count on its own, such as "2×".
	func countAndTimes(of sharing: Friend.Sharing) -> (count: String, times: String)? {
		guard case .times(let poops, _) = sharing, !poops.isEmpty else { return nil }
		return ("\(poops.count)×", times(of: poops))
	}

	private func times(of poops: [SharedPoop]) -> String {
		poops.map { time($0.date) }.joined(separator: ", ")
	}

	/// The last poop from before today, if the friend shares it.
	func lastTime(of sharing: Friend.Sharing) -> String? {
		guard case .times(let poops, let last?) = sharing, poops.isEmpty else { return nil }
		return "Last time: " + (isToday(last) ? "today at " : "") + time(last)
	}

	/// Leaves out the day when it is today.
	func time(_ date: Date) -> String {
		var style = Date.FormatStyle(locale: locale, timeZone: timeZone).hour().minute()
		let time = date.formatted(style)
		if isToday(date) { return time }
		if LocalDay(date, in: timeZone).adding(days: 1) == LocalDay(now, in: timeZone) { return "yesterday at \(time)" }
		style = Date.FormatStyle(locale: locale, timeZone: timeZone).month(.abbreviated).day()
		return "\(date.formatted(style)) at \(time)"
	}

	private var nothingLogged: String { isFromToday ? "Nothing logged yet" : "Nothing logged at the last update" }

	private var isFromToday: Bool { isToday(loadedAt) }

	private func isToday(_ date: Date) -> Bool {
		LocalDay(date, in: timeZone) == LocalDay(now, in: timeZone)
	}
}

nonisolated extension Poop {
	var words: String { "\(shape.title), \(size.title.lowercased()), \(color.title.lowercased())" }
}

nonisolated extension ShareLevel {
	var title: String {
		switch self {
		case .off: "Nothing"
		case .yesNo: "Yes or no"
		case .times: "Times"
		case .details: "Times and details"
		}
	}

	/// What a friend would see on a day with poops at 8:10 AM and 1:45 PM.
	func example(locale: Locale = .current) -> String {
		let poops = [SharedPoop(date: Self.exampleDay + 8 * 3600 + 600), SharedPoop(date: Self.exampleDay + 13 * 3600 + 2700)]
		let words = FriendWords(now: Self.exampleDay, loadedAt: Self.exampleDay, timeZone: .gmt, locale: locale)
		return switch self {
		case .off: words.summary(of: .nothing)
		case .yesNo: words.summary(of: .yesNo(poopedToday: true))
		case .times, .details: words.summary(of: .times(poops, last: poops[1].date))
		}
	}

	var note: String? {
		switch self {
		case .off: nil
		case .yesNo: "They do not see how many or when."
		case .times: "If there are none today, they see the time of your last poop."
		case .details: "They also see the shape, size, and color of each poop today. If there are none today, they see the time of your last poop."
		}
	}

	private static let exampleDay = Date(timeIntervalSince1970: 0)
}
