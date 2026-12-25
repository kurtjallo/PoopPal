import Foundation

nonisolated enum Urgency: Int, Comparable, Sendable {
	case information, soon, rightAway, emergency

	static func < (a: Urgency, b: Urgency) -> Bool {
		a.rawValue < b.rawValue
	}
}

/// One page of a government health agency or a large non-profit hospital.
nonisolated struct HealthSource: Hashable, Sendable {
	let name: String
	/// What the page is about, for the link.
	let topic: String
	let url: URL

	static let bleeding = niddk("bleeding", "gastrointestinal-bleeding")
	static let diarrhea = niddk("diarrhea", "diarrhea")
	static let constipation = niddk("constipation", "constipation")
	static let color = HealthSource(
		name: "Cleveland Clinic", topic: "poop color",
		url: URL(string: "https://my.clevelandclinic.org/health/symptoms/stool-poop-color")!
	)
	static let confusion = medlinePlus("confusion", "003205")
	static let dizziness = medlinePlus("dizziness", "003093")
	static let abdominalPain = medlinePlus("abdominal pain", "003120")
	static let dehydration = medlinePlus("dehydration", "000982")
	static let fever = medlinePlus("fever", "003090")
	static let blockedBowel = medlinePlus("a blocked bowel", "000260")
	static let vomiting = medlinePlus("vomiting", "003117")
	static let weightLoss = medlinePlus("weight loss", "003107")

	private static func niddk(_ topic: String, _ page: String) -> HealthSource {
		HealthSource(
			name: "NIDDK", topic: topic,
			url: URL(string: "https://www.niddk.nih.gov/health-information/digestive-diseases/\(page)/symptoms-causes")!
		)
	}

	private static func medlinePlus(_ topic: String, _ page: String) -> HealthSource {
		HealthSource(name: "MedlinePlus", topic: topic, url: URL(string: "https://medlineplus.gov/ency/article/\(page).htm")!)
	}
}

/// What you logged, and then what one named source says about it. The app adds no advice of its own.
nonisolated struct SourcedMessage: Hashable, Sendable {
	let logged: String
	/// Must not say more than the page of `source`, and must not be weaker than it.
	let says: String
	let source: HealthSource
	/// Shown only if you logged this symptom in the last 48 hours. Nil shows it whenever the rule applies.
	var symptom: Symptom?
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
	var messages: [SourcedMessage]
}

nonisolated struct HealthRule: Sendable {
	enum Topic: Hashable, Sendable {
		case bleeding, loose, constipation, color, symptoms
	}

	let topic: Topic
	/// Holds every message of the rule. Use `advice(for:)` for the ones to show.
	let advice: Advice
	let applies: @Sendable (HealthFacts) -> Bool

	init(
		_ id: Advice.ID,
		_ topic: Topic,
		_ urgency: Urgency,
		_ messages: [SourcedMessage],
		applies: @escaping @Sendable (HealthFacts) -> Bool
	) {
		self.topic = topic
		self.advice = Advice(id: id, urgency: urgency, messages: messages)
		self.applies = applies
	}

	func advice(for facts: HealthFacts) -> Advice {
		var advice = advice
		advice.messages.removeAll { message in
			message.symptom.map { !facts.hasRecent([$0]) } ?? false
		}
		return advice
	}

	/// Matches "Health rules" in `docs/system-design.md`. Most urgent first.
	/// Only the first matching row of each topic is shown. The symptoms topic needs no poop, so it
	/// is the safety net: bleeding, loose, or constipation advice of the same or a higher urgency hides it.
	/// Color advice never hides it, because it does not mention symptoms.
	static let all: [HealthRule] = [
		HealthRule(.bleedingEmergency, .bleeding, .emergency, [SourcedMessage(
			logged: "You logged a red, black, tarry, or bloody poop, and you logged feeling faint or confused. Call your local emergency number now.",
			says: "NIDDK, part of the US National Institutes of Health, says that fainting or feeling lightheaded can be a symptom of sudden bleeding in the digestive tract, and that confusion can be a symptom of shock. It says to seek medical help right away for symptoms of sudden bleeding, and emergency medical help right away for symptoms of shock, because shock is life-threatening.",
			source: .bleeding
		)]) { $0.hasPossibleBlood && $0.hasRecent(.faintOrConfused) },
		HealthRule(.bleeding, .bleeding, .rightAway, [SourcedMessage(
			logged: "You logged visible blood, a tarry poop, or a red or black color without a known cause.",
			says: "NIDDK, part of the US National Institutes of Health, lists black or tarry stool, and dark or bright red blood mixed with stool, as symptoms of sudden (acute) bleeding in the digestive tract. It says to seek medical help right away if you have symptoms of acute or severe bleeding there.",
			source: .bleeding
		)]) { $0.hasUnexplainedBloodSign },
		HealthRule(.looseWithSymptoms, .loose, .rightAway, [SourcedMessage(
			logged: "You logged a mushy or liquid poop, and one or more of these: high fever, severe pain, vomiting, dehydration, or feeling faint or confused.",
			says: "On its page about diarrhea, NIDDK, part of the US National Institutes of Health, says adults with diarrhea should talk with a doctor right away if they have symptoms such as high fever, severe pain in the abdomen or rectum, frequent vomiting, a change in mental state, or symptoms of dehydration, which may include feeling lightheaded.",
			source: .diarrhea
		)]) { $0.hasRecentLoosePoop && $0.hasRecent(.seriousWithLoosePoop) },
		HealthRule(.sixLooseInADay, .loose, .rightAway, [SourcedMessage(
			logged: "You logged six or more mushy or liquid poops within 24 hours.",
			says: "NIDDK, part of the US National Institutes of Health, says adults with six or more loose stools a day should talk with a doctor right away.",
			source: .diarrhea
		)]) { $0.hasSixLoosePoopsInADay },
		HealthRule(.looseThreeDays, .loose, .rightAway, [SourcedMessage(
			logged: "You logged mushy or liquid poops on 3 days in a row.",
			says: "NIDDK, part of the US National Institutes of Health, says adults with diarrhea that lasts more than 2 days should talk with a doctor right away.",
			source: .diarrhea
		)]) { $0.hasLoosePoopsThreeDaysInARow },
		HealthRule(.constipationWithSymptoms, .constipation, .rightAway, [SourcedMessage(
			logged: "You logged few or hard poops this week, and one or more of these: severe pain, vomiting, fever, blood, lower back pain, weight loss, or not passing gas.",
			says: "NIDDK, part of the US National Institutes of Health, says you should see a doctor right away if you have constipation and any of these: bleeding from your rectum, blood in your stool, constant pain in your abdomen, inability to pass gas, vomiting, fever, lower back pain, or losing weight without trying.",
			source: .constipation
		)]) {
			($0.isMostlyHard(atLeast: 1) || $0.hasConfirmedFewPoops)
				&& $0.hasThisWeek(.seriousWithConstipation)
		},
		HealthRule(.seriousSymptom, .symptoms, .rightAway, [
			SourcedMessage(
				logged: "You logged confusion.",
				says: "MedlinePlus, from the US National Library of Medicine, says to call the local emergency number if confusion has come on suddenly, if this is the first time someone becomes confused for no reason, or if there are other symptoms, such as fever, headache, or feeling faint. It says to contact your health care provider if you have been experiencing confusion.",
				source: .confusion, symptom: .confusion
			),
			SourcedMessage(
				logged: "You logged feeling faint.",
				says: "MedlinePlus, from the US National Library of Medicine, describes feeling that you might faint as a kind of dizziness. It says to call your local emergency number or go to an emergency room if you are dizzy and have, for example, fainting with loss of alertness for more than a few minutes, chest pain, an irregular heart rate, shortness of breath, weakness, or trouble keeping fluids down. It says to contact your health care provider if you are dizzy for the first time, or if you have new or worsening symptoms.",
				source: .dizziness, symptom: .faint
			),
			SourcedMessage(
				logged: "You logged severe pain.",
				says: "On its page about abdominal pain, MedlinePlus, from the US National Library of Medicine, says to get medical help right away or call the local emergency number if, for example, you have sudden, sharp abdominal pain, your belly is rigid and hard to the touch, you have blood in your stool, or you are unable to pass stool. It says to contact your health care provider if abdominal pain does not improve in 24 to 48 hours.",
				source: .abdominalPain, symptom: .severePain
			),
			SourcedMessage(
				logged: "You logged dehydration.",
				says: "MedlinePlus, from the US National Library of Medicine, says that severe dehydration is a life-threatening emergency. It says to call the local emergency number if, for example, the person loses consciousness, has any other change in alertness, such as confusion, has a fever over 102°F (38.8°C), or does not get better with treatment.",
				source: .dehydration, symptom: .dehydration
			),
			SourcedMessage(
				logged: "You logged a high fever.",
				says: "MedlinePlus, from the US National Library of Medicine, says to call the local emergency number if you have a fever and, for example, seem confused, have a seizure, difficulty breathing, a stiff neck, or a very bad headache. It says adults should contact their health care provider right away if, for example, a fever stays at or keeps rising above 103°F (39.4°C), lasts longer than 48 to 72 hours, or is 105°F (40.6°C) or higher, unless it comes down easily with treatment and you are comfortable.",
				source: .fever, symptom: .highFever
			),
			SourcedMessage(
				logged: "You logged not passing gas.",
				says: "On its page about a blocked bowel, MedlinePlus, from the US National Library of Medicine, says to contact your health care provider if you cannot pass stool or gas, have a swollen abdomen that does not go away, or keep vomiting.",
				source: .blockedBowel, symptom: .cannotPassGas
			),
		]) { $0.hasRecent(.seriousAlone) },
		HealthRule(.unusualColor, .color, .soon, [SourcedMessage(
			logged: "You have not logged a brown poop for more than 3 days.",
			says: "Cleveland Clinic, a US non-profit medical center, says that poop color most often comes from something you ate, but can be a sign of a health condition. It says to contact a healthcare provider if your poop is any other shade than brown, especially if you have other symptoms, or if it does not go back to brown within a few days.",
			source: .color
		)]) { $0.hasUnusualColorForMoreThanThreeDays },
		HealthRule(.symptomToMention, .symptoms, .soon, [
			SourcedMessage(
				logged: "You logged vomiting.",
				says: "MedlinePlus, from the US National Library of Medicine, says to call the local emergency number or go to an emergency room if you think the vomiting is from poisoning, or if you notice blood or dark, coffee-colored material in the vomit. It says to contact your health care provider right away or seek medical care if, for example, you vomited 3 or more times in 1 day, have been vomiting for longer than 24 hours, could not keep any fluids down for 12 hours or more, or have severe belly pain.",
				source: .vomiting, symptom: .vomiting
			),
			SourcedMessage(
				logged: "You logged weight loss.",
				says: "MedlinePlus, from the US National Library of Medicine, says to contact your health care provider if you have lost more than 10 pounds (4.5 kilograms) or 5% of your normal body weight over 6 to 12 months or less and do not know the reason, or if you have other symptoms in addition to the weight loss.",
				source: .weightLoss, symptom: .weightLoss
			),
		]) { $0.hasRecent(.worthMentioning) },
		HealthRule(.constipation, .constipation, .information, [SourcedMessage(
			logged: "You logged few or hard poops this week.",
			says: "NIDDK, part of the US National Institutes of Health, lists fewer than three bowel movements a week, and hard, dry, or lumpy stools, as symptoms of constipation. It says you should see a doctor if your symptoms do not go away with self-care, or if you have a family history of colon or rectal cancer.",
			source: .constipation
		)]) { $0.isMostlyHard(atLeast: 2) || $0.hasConfirmedFewPoops },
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
		.map { $0.advice(for: facts) }

	var questions = facts.unansweredColors
	if facts.needsLoggedEveryPoopAnswer { questions.append(.loggedEveryPoop) }
	return HealthCheck(advice: advice, questions: questions)
}
