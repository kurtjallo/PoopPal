import Foundation

/// What your own card on the dashboard shows.
nonisolated enum TodayCard: Hashable, Sendable {
	case question
	/// You tapped **Not yet** today.
	case notYet
	/// Newest first.
	case poops([LogEntry])

	/// A poop counts as today when its moment falls on the current calendar day in `timeZone`.
	/// The stored `localDay` is ignored, because after a flight it can be a day that is not today here.
	/// The server uses the same rule for friends, so both show the same count.
	init(entries: [LogEntry], now: Date, timeZone: TimeZone, notYetDay: LocalDay?) {
		let today = LocalDay(now, in: timeZone)
		let poops = entries
			.filter { $0.poop != nil && LocalDay($0.occurredAt, in: timeZone) == today }
			.sorted { $0.occurredAt > $1.occurredAt }
		self = if !poops.isEmpty {
			.poops(poops)
		} else if notYetDay == today {
			.notYet
		} else {
			.question
		}
	}
}
