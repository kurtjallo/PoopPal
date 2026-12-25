import Foundation

/// What the last screen of the log flow shows for one saved log.
nonisolated enum LogResult: Hashable, Sendable {
	case celebrate
	/// Replaces the celebration. Both parts can be empty, after a harmless answer to the color question.
	case calm(advice: [Advice], question: ColorQuestion?)

	/// - Parameter entries: The whole history, with `entry` in it.
	init(for entry: LogEntry, in entries: [LogEntry], now: Date, timeZone: TimeZone, loggedEveryPoop: Bool?) {
		let advice = Self.advice(for: entry, in: entries, now: now, timeZone: timeZone, loggedEveryPoop: loggedEveryPoop)
		let isRedOrBlack = entry.poop?.color == .red || entry.poop?.color == .black
		self = advice.isEmpty && !isRedOrBlack
			? .celebrate
			: .calm(advice: advice, question: ColorQuestion(for: entry))
	}

	/// Checks every rule and not only the advice on the dashboard. There, an older warning can hide the one
	/// that this log causes.
	private static func advice(
		for entry: LogEntry,
		in entries: [LogEntry],
		now: Date,
		timeZone: TimeZone,
		loggedEveryPoop: Bool?
	) -> [Advice] {
		guard entry.occurredAt >= now - 7 * 24 * 60 * 60 else { return [] }
		let facts = HealthFacts(entries, now: now, timeZone: timeZone, loggedEveryPoop: loggedEveryPoop)
		let causedByEntry = HealthRule.all
			.filter { $0.applies(facts) }
			.map { $0.advice(for: facts) }
			.filter { $0.urgency >= .soon && $0.id.involves(entry) }
		let shown = checkHealth(entries, now: now, timeZone: timeZone, loggedEveryPoop: loggedEveryPoop).advice
			.filter(causedByEntry.contains)
		// The table is in order of urgency, so the first match is the one that must never be missing.
		guard let mostUrgent = causedByEntry.first else { return [] }
		return shown.contains { $0.urgency >= mostUrgent.urgency } ? shown : [mostUrgent] + shown
	}
}

private nonisolated extension Advice.ID {
	/// True when this log is one of the reasons for the advice.
	func involves(_ entry: LogEntry) -> Bool {
		func has(_ symptoms: Set<Symptom>) -> Bool { !entry.symptoms.isDisjoint(with: symptoms) }

		return switch self {
		case .bleedingEmergency: has(.faintOrConfused) || entry.hasBloodSign || ColorQuestion(for: entry) != nil
		case .bleeding: entry.hasBloodSign
		case .looseWithSymptoms: entry.isLoose || has(.seriousWithLoosePoop)
		case .sixLooseInADay, .looseThreeDays: entry.isLoose
		case .constipationWithSymptoms: entry.isHard || has(.seriousWithConstipation)
		case .constipation: entry.isHard
		case .unusualColor: entry.poop.map { $0.color != .brown } == true && !entry.hasExplainedColor
		case .seriousSymptom: has(.seriousAlone)
		case .symptomToMention: has(.worthMentioning)
		}
	}
}
