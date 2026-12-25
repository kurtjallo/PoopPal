import Foundation

nonisolated enum Urgency: Int, Comparable, Sendable {
	case selfCare, soon, rightAway, emergency

	static func < (a: Urgency, b: Urgency) -> Bool {
		a.rawValue < b.rawValue
	}
}

nonisolated enum HealthSource: Hashable, Sendable {
	case bleeding, diarrhea, constipation, color

	var name: String {
		switch self {
		case .bleeding, .diarrhea, .constipation: "NIDDK"
		case .color: "Cleveland Clinic"
		}
	}

	var url: URL {
		switch self {
		case .bleeding: Self.niddk("gastrointestinal-bleeding")
		case .diarrhea: Self.niddk("diarrhea")
		case .constipation: Self.niddk("constipation")
		case .color: URL(string: "https://my.clevelandclinic.org/health/symptoms/stool-poop-color")!
		}
	}

	private static func niddk(_ topic: String) -> URL {
		URL(string: "https://www.niddk.nih.gov/health-information/digestive-diseases/\(topic)/symptoms-causes")!
	}
}

/// What to show for one matching rule. Show it, but do not save or upload it.
nonisolated struct Advice: Identifiable, Hashable, Sendable {
	enum ID: Hashable, Sendable {
		case bleedingEmergency, bleeding
		case looseWithSymptoms, sixLooseInADay, looseThreeDays
		case constipationWithSymptoms, constipation
		case unusualColor
		case seriousSymptom, symptomToMention
	}

	let id: ID
	let urgency: Urgency
	let message: String
	let source: HealthSource
}

nonisolated struct HealthRule: Sendable {
	enum Topic: Hashable, Sendable {
		case bleeding, loose, constipation, color, symptoms
	}

	let topic: Topic
	let advice: Advice
	let applies: @Sendable (HealthFacts) -> Bool

	init(
		_ id: Advice.ID,
		_ topic: Topic,
		_ urgency: Urgency,
		_ message: String,
		source: HealthSource,
		applies: @escaping @Sendable (HealthFacts) -> Bool
	) {
		self.topic = topic
		self.advice = Advice(id: id, urgency: urgency, message: message, source: source)
		self.applies = applies
	}

	/// Matches "Health rules" in `docs/system-design.md`. Most urgent first.
	/// Only the first matching row of each topic is shown. The symptoms topic needs no poop, so it
	/// is the safety net: bleeding, loose, or constipation advice of the same or a higher urgency hides it.
	/// Color advice never hides it, because it does not mention symptoms.
	static let all: [HealthRule] = [
		HealthRule(
			.bleedingEmergency, .bleeding, .emergency,
			"You logged a red, black, tarry, or bloody poop, and you logged feeling faint or confused. Call your local emergency number now. A doctor needs to check this without delay.",
			source: .bleeding
		) { $0.hasPossibleBlood && $0.hasRecent(.faintOrConfused) },
		HealthRule(
			.bleeding, .bleeding, .rightAway,
			"You logged visible blood, a tarry poop, or a red or black color without a known cause. There are many possible causes, so a doctor needs to check it.",
			source: .bleeding
		) { $0.hasUnexplainedBloodSign },
		HealthRule(
			.looseWithSymptoms, .loose, .rightAway,
			"You logged a mushy or liquid poop, and a symptom such as high fever, severe pain, vomiting, dehydration, or feeling faint or confused. A doctor needs to know about these together.",
			source: .diarrhea
		) { $0.hasRecentLoosePoop && $0.hasRecent(.seriousWithLoosePoop) },
		HealthRule(
			.sixLooseInADay, .loose, .rightAway,
			"You logged six or more mushy or liquid poops within 24 hours. A doctor can tell you what to do next and how to avoid dehydration.",
			source: .diarrhea
		) { $0.hasSixLoosePoopsInADay },
		HealthRule(
			.looseThreeDays, .loose, .rightAway,
			"You logged mushy or liquid poops on 3 days in a row. A doctor can tell you what to do next and how to avoid dehydration.",
			source: .diarrhea
		) { $0.hasLoosePoopsThreeDaysInARow },
		HealthRule(
			.constipationWithSymptoms, .constipation, .rightAway,
			"You logged few or hard poops this week, and a symptom such as severe pain, vomiting, fever, blood, lower back pain, weight loss, or not passing gas. A doctor needs to know about these together.",
			source: .constipation
		) {
			($0.isMostlyHard(atLeast: 1) || $0.hasConfirmedFewPoops)
				&& $0.hasThisWeek(.seriousWithConstipation)
		},
		HealthRule(
			.seriousSymptom, .symptoms, .rightAway,
			"You logged severe pain, high fever, dehydration, not passing gas, or feeling faint or confused. A doctor needs to know about this, even if you have no poop to log.",
			source: .diarrhea
		) { $0.hasRecent(.seriousAlone) },
		HealthRule(
			.unusualColor, .color, .soon,
			"You have not logged a brown poop for more than 3 days. Food is often the reason, but a doctor can check for other causes.",
			source: .color
		) { $0.hasUnusualColorForMoreThanThreeDays },
		HealthRule(
			.symptomToMention, .symptoms, .soon,
			"You logged vomiting or weight loss without trying. A doctor can check for the cause.",
			source: .constipation
		) { $0.hasRecent(.worthMentioning) },
		HealthRule(
			.constipation, .constipation, .selfCare,
			"You logged few or hard poops this week. More fiber, more water, and moving more may help. Check with a doctor if this does not get better, or if colon or rectal cancer runs in your family.",
			source: .constipation
		) { $0.isMostlyHard(atLeast: 2) || $0.hasConfirmedFewPoops },
	]
}

nonisolated extension Set<Symptom> {
	static let faintOrConfused: Self = [.faint, .confusion]
	static let seriousWithLoosePoop: Self = [.highFever, .severePain, .vomiting, .dehydration, .faint, .confusion]
	static let seriousWithConstipation: Self = [
		.severePain, .vomiting, .fever, .highFever, .visibleBlood,
		.lowerBackPain, .weightLoss, .cannotPassGas,
	]
	static let seriousAlone: Self = [.severePain, .cannotPassGas, .faint, .confusion, .dehydration, .highFever]
	static let worthMentioning: Self = [.vomiting, .weightLoss]
}

nonisolated enum HealthQuestion: Hashable, Sendable {
	case color(ColorQuestion, entryID: LogEntry.ID)
	/// "Did you log every poop?" Pass the answer back as `loggedEveryPoop`.
	case loggedEveryPoop
}

nonisolated struct HealthCheck: Hashable, Sendable {
	/// Most urgent first.
	var advice: [Advice]
	/// Ask these in order. An unanswered color question replaces its warning, so do not drop it.
	var questions: [HealthQuestion]
}

/// - Parameters:
///   - entries: The whole history, in any order. A shortened history hides the constipation question.
///   - loggedEveryPoop: The answer to `HealthQuestion.loggedEveryPoop`. Use it for the current day only.
nonisolated func checkHealth(
	_ entries: [LogEntry],
	now: Date,
	timeZone: TimeZone,
	loggedEveryPoop: Bool? = nil
) -> HealthCheck {
	let facts = HealthFacts(entries, now: now, timeZone: timeZone, loggedEveryPoop: loggedEveryPoop)

	var shownTopics: Set<HealthRule.Topic> = []
	let matches = HealthRule.all.filter { $0.applies(facts) && shownTopics.insert($0.topic).inserted }
	let highestOther = matches.filter { $0.topic != .symptoms && $0.topic != .color }.map(\.advice.urgency).max()
	let advice = matches
		.filter { rule in
			guard rule.topic == .symptoms, let highestOther else { return true }
			return rule.advice.urgency > highestOther
		}
		.map(\.advice)

	var questions = facts.unansweredColors
	if facts.needsLoggedEveryPoopAnswer { questions.append(.loggedEveryPoop) }
	return HealthCheck(advice: advice, questions: questions)
}
