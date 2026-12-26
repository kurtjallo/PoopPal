import CryptoKit
import Foundation

// Run it with doctor-review.sh. The messages, sources, answers, and examples come from the app's own code.
// The descriptions are written here, so every example says what it expects. If a limit changes, this stops,
// and someone must correct the description before a new packet can exist.

private let now = Date(timeIntervalSince1970: 1_798_286_400) // 2026-12-26 12:00 UTC
private let hour: TimeInterval = 3600
private let day: TimeInterval = 24 * hour

private func stop(_ reason: String) -> Never {
	FileHandle.standardError.write(Data("doctor-review: \(reason)\n".utf8))
	exit(1)
}

private func read(_ path: String) -> String {
	guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { stop("cannot read \(path)") }
	return text
}

private let card = read("PoopPal/Health/AdviceCard.swift")
private let questions = read("PoopPal/Health/HealthQuestionViews.swift")
private let gate = read("PoopPal/Health/AgeGate.swift")
private let teenCard = read("PoopPal/Health/TellAnAdult.swift")
private let calm = read("PoopPal/Health/CalmResult.swift")

/// Returns the words between the quotation marks, after it proves that the app's code holds this exact line.
private func words(_ line: String, in file: String) -> String {
	guard file.contains(line) else { stop("the app no longer contains: \(line)") }
	guard let start = line.firstIndex(of: "\""), let end = line.lastIndex(of: "\"") else { stop("no quotation marks: \(line)") }
	return String(line[line.index(after: start)..<end])
}

private func title(_ urgency: Urgency) -> String {
	switch urgency {
	case .information, .soon: words(#"case .information, .soon: "Health information""#, in: card)
	case .rightAway: words(#"case .rightAway: "Important health information""#, in: card)
	case .emergency: words(#"case .emergency: "Get emergency help now""#, in: card)
	}
}

private struct Description {
	let name: String
	/// When the message appears.
	let when: String
	/// What the source says, as closely as possible.
	let source: String
	/// What the source does not say, so it is our choice.
	let ours: String
}

private func list(_ symptoms: Set<Symptom>) -> String {
	Symptom.allCases.filter(symptoms.contains).map { $0.title.lowercased() }.joined(separator: ", ")
}

private func describe(_ id: Advice.ID) -> Description {
	switch id {
	case .bleedingEmergency: Description(
		name: "Possible bleeding with faintness or confusion",
		when: "A blood sign in the last 7 days, or a red or black poop in the last 7 days whose color question has no answer yet. Also one of these in the last 48 hours: \(list(.faintOrConfused)). They do not need to be in the same log.",
		source: "Fainting and feeling lightheaded can come with acute bleeding. Confusion is a sign of shock. \"If you have symptoms of shock, seek emergency medical help right away.\"",
		ours: "Both time limits. Feeling faint alone, without confusion, is enough. A red or black color counts before the person answers the question about it."
	)
	case .bleeding: Description(
		name: "A blood sign",
		when: "A blood sign in the last 7 days. A blood sign is \"visible blood\", \"tar-like poop\", or a red or black color with the answer \"I don't know\".",
		source: "\"Acute bleeding begins suddenly.\" \"If you have symptoms of acute or severe GI bleeding, seek medical help right away.\" Black or tarry stool and red blood in stool are on the list.",
		ours: "The 7 days. One small streak of blood gives the same message as a lot of blood, because the app does not ask how much. The color answer \"food\" or \"medicine\" stops this message."
	)
	case .looseWithSymptoms: Description(
		name: "Loose poop with a serious symptom",
		when: "A type 6 or 7 poop in the last 48 hours, and one of these in the last 48 hours: \(list(.seriousWithLoosePoop)). They do not need to be in the same log.",
		source: "With diarrhea, talk with a doctor right away for a change in mental state, frequent vomiting, severe pain, dehydration, or high fever.",
		ours: "The 48 hours. One loose poop is enough, but the source means diarrhea, which it describes as three or more loose stools a day. The source says \"frequent vomiting\", and the app counts any vomiting. The source does not list feeling faint, but it lists feeling lightheaded as a symptom of dehydration."
	)
	case .sixLooseInADay: Description(
		name: "Six loose poops in a day",
		when: "Six type 6 or 7 poops, with 24 hours or less between the first and the sixth. The message stays for 48 hours after the last of the six.",
		source: "\"Six or more loose stools per day.\"",
		ours: "Any 24 hours count, not a calendar day. The message stays for 48 hours."
	)
	case .looseThreeDays: Description(
		name: "Loose poops three days in a row",
		when: "At least one type 6 or 7 poop on each of 3 calendar days in a row. The third day is today or yesterday.",
		source: "\"Diarrhea lasting more than 2 days.\"",
		ours: "We read \"more than 2 days\" as the third calendar day. One loose poop a day is enough, and solid poops between them do not matter."
	)
	case .constipationWithSymptoms: Description(
		name: "Constipation with a serious symptom",
		when: "The constipation pattern (see R10, but one hard poop is enough here), and one of these in the last 7 days: \(list(.seriousWithConstipation)).",
		source: "See a doctor right away with constipation and bleeding, blood in the stool, constant pain, no gas, vomiting, fever, lower back pain, or losing weight without trying.",
		ours: "The 7 days. One hard poop is enough if more than half of the week's poops are hard, for example if it is the only one. The source says \"constant pain\", and the app counts \"severe pain\"."
	)
	case .seriousSymptom: Description(
		name: "A serious symptom, with or without a poop",
		when: "One of these in the last 48 hours, with or without a poop: \(list(.seriousAlone)).",
		source: "Each symptom has its own MedlinePlus page. The sentences come from its part \"When to Contact a Medical Professional\".",
		ours: "The whole rule. We added it for people who feel ill but have no poop to log. The 48 hours are also ours. The app shows only the messages for the symptoms that were logged. It does not ask where the pain is, how high the fever is, or if confusion came on suddenly. The page about a blocked bowel does not say \"right away\"."
	)
	case .unusualColor: Description(
		name: "No brown poop for more than three days",
		when: "The latest poops are all green, yellow, red, black, or pale, and they cover at least 4 calendar days. A brown poop ends the count. A gap of more than 3 days between poops starts a new count. The app skips a color that food or medicine explains.",
		source: "\"Contact a healthcare provider if your poop doesn't go back to brown within a few days.\" The same page also says to contact a provider for any color other than brown, \"especially if you have other symptoms\".",
		ours: "We read \"a few days\" as more than 3 days. Pale poop has no faster rule. The app does not ask about yellow skin or dark urine."
	)
	case .symptomToMention: Description(
		name: "Vomiting or weight loss, with or without a poop",
		when: "One of these in the last 48 hours, with or without a poop: \(list(.worthMentioning)).",
		source: "Each symptom has its own MedlinePlus page. The sentences come from its part \"When to Contact a Medical Professional\".",
		ours: "The whole rule, and the 48 hours. The app shows only the messages for the symptoms that were logged. The app does not ask how often someone vomits, or whether there is blood in it."
	)
	case .constipation: Description(
		name: "Constipation alone",
		when: "One of two patterns. (a) More than half of the poops in the last 7 days are type 1 or 2, and there are at least two of them. (b) There are fewer than 3 poops in the last 7 days, the log is at least 7 days old, and the person confirms that no poop is missing (question Q3).",
		source: "\"Fewer than three bowel movements a week\" and \"stools that are hard, dry, or lumpy\". \"You should see a doctor if your symptoms do not go away with self-care or you have a family history of colon or rectal cancer.\"",
		ours: "\"More than half\" and \"at least two\". The app does not say what self-care is. The message never becomes stronger with time, also not after many days without a poop."
	)
	}
}

// MARK: Examples

private func poop(
	_ shape: StoolShape = .smoothSnake, _ color: StoolColor = .brown, cause: ColorCause? = nil,
	ago: TimeInterval = 0, with symptoms: Set<Symptom> = []
) -> LogEntry {
	LogEntry(
		kind: .poop(Poop(shape: shape, size: .medium, color: color, colorCause: cause)),
		occurredAt: now - ago, timeZone: .gmt, symptoms: symptoms
	)
}

private func checkIn(_ symptoms: Set<Symptom>, ago: TimeInterval = 0) -> LogEntry {
	LogEntry(kind: .checkIn, occurredAt: now - ago, timeZone: .gmt, symptoms: symptoms)
}

private func series(_ count: Int, every step: TimeInterval, _ make: (TimeInterval) -> LogEntry) -> [LogEntry] {
	(0..<count).map { make(Double($0) * step) }
}

private struct Example {
	let text: String
	let entries: [LogEntry]
	var noneMissing: Bool?
	let expected: [Advice.ID]
}

private let numbers = Dictionary(uniqueKeysWithValues: HealthRule.all.enumerated().map { ($1.advice.id, "R\($0 + 1)") })

private func row(_ example: Example) -> String {
	let check = checkHealth(example.entries, now: now, timeZone: .gmt, loggedEveryPoop: example.noneMissing)
	let shown = check.advice.map(\.id)
	guard shown == example.expected else {
		stop("\"\(example.text)\" now shows \(shown), not \(example.expected). Correct the example and the descriptions.")
	}
	var result = check.advice.map { "\(numbers[$0.id]!): \(title($0.urgency))" }
	for question in check.questions {
		switch question {
		case .color(.red, _): result.append("Question Q1")
		case .color(.black, _): result.append("Question Q2")
		case .loggedEveryPoop: result.append("Question Q3")
		}
	}
	return "| \(example.text) | \(result.isEmpty ? "**Nothing**" : result.joined(separator: "<br>")) |"
}

private func quietRow(_ example: Example) -> String {
	let text = row(example)
	guard text.hasSuffix("**Nothing** |") else { stop("not a quiet case: \(text)") }
	return text
}

private let quiet: [Example] = [
	Example(text: "Fever, not high, without a poop", entries: [checkIn([.fever])], expected: []),
	Example(text: "Fever, not high, with a loose poop", entries: [poop(.liquid, with: [.fever])], expected: []),
	Example(text: "Lower back pain, without constipation", entries: [checkIn([.lowerBackPain])], expected: []),
	Example(text: "Mild pain every day for 14 days, with normal poops", entries: series(14, every: day) { poop(ago: $0, with: [.mildPain]) }, expected: []),
	Example(text: "Straining and \"feels unfinished\" every day for 14 days, with normal poops", entries: series(14, every: day) { poop(ago: $0, with: [.straining, .unfinished]) }, expected: []),
	Example(text: "Five loose poops in 24 hours", entries: series(5, every: 5 * hour) { poop(.liquid, ago: $0) }, expected: []),
	Example(text: "Loose poops on 2 days in a row", entries: series(2, every: day) { poop(.liquid, ago: $0) }, expected: []),
	Example(text: "Loose poops every second day for 14 days", entries: series(7, every: 2 * day) { poop(.liquid, ago: $0) }, expected: []),
	Example(text: "Pale poops on 3 days in a row", entries: series(3, every: day) { poop(.smoothSnake, .pale, ago: $0) }, expected: []),
	Example(text: "Black poops for 10 days, each with the answer \"medicine or supplements\"", entries: series(10, every: day) { poop(.smoothSnake, .black, cause: .medicine, ago: $0) }, expected: []),
	Example(text: "Red poops for 10 days, each with the answer \"something I ate or drank\"", entries: series(10, every: day) { poop(.smoothSnake, .red, cause: .food, ago: $0) }, expected: []),
	Example(text: "One hard poop, and no other poop this week, in a log that is 3 days old", entries: [poop(.pebbles, ago: 3 * day)], expected: []),
	Example(text: "No poop for 5 days, in a log that is 5 days old", entries: [poop(ago: 5 * day)], expected: []),
	Example(text: "Visible blood 8 days ago, and normal poops since", entries: [poop(ago: 8 * day, with: [.visibleBlood])] + series(4, every: day) { poop(ago: $0) }, expected: []),
	Example(text: "Severe pain 3 days ago, and nothing since", entries: [checkIn([.severePain], ago: 3 * day)], expected: []),
]

private let edges: [Example] = [
	Example(text: "Visible blood 6 days ago", entries: [poop(ago: 6 * day, with: [.visibleBlood])], expected: [.bleeding]),
	Example(text: "Visible blood 6 days ago, and feeling faint 47 hours ago", entries: [poop(ago: 6 * day, with: [.visibleBlood]), checkIn([.faint], ago: 47 * hour)], expected: [.bleedingEmergency]),
	Example(text: "Visible blood 6 days ago, and feeling faint 49 hours ago", entries: [poop(ago: 6 * day, with: [.visibleBlood]), checkIn([.faint], ago: 49 * hour)], expected: [.bleeding]),
	Example(text: "Black poop with no answer yet", entries: [poop(.smoothSnake, .black)], expected: []),
	Example(text: "Black poop with no answer yet, and confusion", entries: [poop(.smoothSnake, .black, with: [.confusion])], expected: [.bleedingEmergency]),
	Example(text: "Red poop with the answer \"something I ate or drank\", and feeling faint", entries: [poop(.smoothSnake, .red, cause: .food, with: [.faint])], expected: [.seriousSymptom]),
	Example(text: "Red poop with the answer \"I don't know\"", entries: [poop(.smoothSnake, .red, cause: .unknown)], expected: [.bleeding]),
	Example(text: "Six loose poops in exactly 24 hours", entries: series(6, every: 4.8 * hour) { poop(.mushy, ago: $0) }, expected: [.sixLooseInADay]),
	Example(text: "Six loose poops in 25 hours, on 2 calendar days", entries: series(6, every: 5 * hour) { poop(.mushy, ago: $0) }, expected: []),
	Example(text: "Loose poops today, yesterday, and the day before", entries: series(3, every: day) { poop(.mushy, ago: $0) }, expected: [.looseThreeDays]),
	Example(text: "One loose poop 40 hours ago, and vomiting now", entries: [poop(.liquid, ago: 40 * hour), checkIn([.vomiting])], expected: [.looseWithSymptoms, .symptomToMention]),
	Example(text: "Vomiting, with no poop", entries: [checkIn([.vomiting])], expected: [.symptomToMention]),
	Example(text: "High fever, with no poop", entries: [checkIn([.highFever])], expected: [.seriousSymptom]),
	Example(text: "Green poops today and on each of the last 3 days", entries: series(4, every: day) { poop(.smoothSnake, .green, ago: $0) }, expected: [.unusualColor]),
	Example(text: "Pale poops today and on each of the last 3 days", entries: series(4, every: day) { poop(.smoothSnake, .pale, ago: $0) }, expected: [.unusualColor]),
	Example(text: "Two hard poops and one smooth poop this week", entries: [poop(.pebbles, ago: day), poop(.lumpyLog, ago: 2 * day), poop(ago: 3 * day)], expected: [.constipation]),
	Example(text: "Two hard poops and two smooth poops this week", entries: [poop(.pebbles, ago: day), poop(.lumpyLog, ago: 2 * day), poop(ago: 3 * day), poop(ago: 4 * day)], expected: []),
	Example(text: "One hard poop as the only poop this week, and lower back pain", entries: [poop(.pebbles, ago: day, with: [.lowerBackPain])], expected: [.constipationWithSymptoms]),
	Example(text: "No poop for 14 days, with no answer yet", entries: [poop(ago: 14 * day)], expected: []),
	Example(text: "No poop for 14 days, and \"yes, that is all of them\"", entries: [poop(ago: 14 * day)], noneMissing: true, expected: [.constipation]),
	Example(text: "Hard poop with visible blood", entries: [poop(.pebbles, with: [.visibleBlood])], expected: [.bleeding, .constipationWithSymptoms]),
]

// MARK: The packet

private let answerLine = "**Your answer:** ☐ OK ☐ Change to: ______________________________"

private func shown(_ message: SourcedMessage) -> String {
	let link = words(#"Text("Read more about \(message.source.topic) from \(message.source.name)")"#, in: card)
		.replacing(#"\(message.source.topic)"#, with: message.source.topic)
		.replacing(#"\(message.source.name)"#, with: message.source.name)
	return """
	> \(message.logged)
	>
	> \(message.says)
	>
	> [\(link)](\(message.source.url.absoluteString))
	"""
}

private func rule(_ advice: Advice) -> String {
	let text = describe(advice.id)
	return """
	### \(numbers[advice.id]!). \(text.name)

	**Appears when:** \(text.when)

	**The app shows:**

	> **\(title(advice.urgency))**
	>
	\(advice.messages.map(shown).joined(separator: "\n>\n"))

	**Source:** \(text.source)

	**Our own choice, not from the source:** \(text.ours)

	\(answerLine)
	"""
}

private func answers(_ question: ColorQuestion) -> String {
	question.answers.map { answer in
		let (text, effect): (String, String) = switch (answer, question) {
		case (.blood, _): (words(#"("It looked like blood", nil)"#, in: questions), "Saves \"visible blood\". R2 appears.")
		case (.tarry, _): (words(#"("It was sticky, like tar", nil)"#, in: questions), "Saves \"tar-like poop\". R2 appears.")
		case (.medicine, _): (
			words(#"case .medicine: ("Medicine or supplements", "#, in: questions) + ". "
				+ words(#""Such as iron pills or Pepto-Bismol")"#, in: questions),
			"No warning. The color is ignored."
		)
		case (.food, .red): (
			words(#"case .red: ("Something I ate or drank", "#, in: questions) + ". "
				+ words(#""Such as beets, cranberries, tomato juice, or red food coloring")"#, in: questions),
			"No warning. The color is ignored."
		)
		case (.food, .black): (
			words(#"case .black: ("Something I ate", "#, in: questions) + ". "
				+ words(#""Such as blueberries or dark, leafy vegetables")"#, in: questions),
			"No warning. The color is ignored."
		)
		case (.unknown, _): (words(#"("I don't know", nil)"#, in: questions), "Counts as a blood sign. R2 appears.")
		}
		return "| \(text) | \(effect) |"
	}.joined(separator: "\n")
}

private func body() -> String {
	"""
	## What you are reviewing

	PoopPal is an iPhone app for people who are 13 or over. People log each poop: a shape (Bristol types 1 to 7), a size, a color, and optional symptoms. They can also log symptoms without a poop, and mark a log with "On my period". No rule uses that mark, so it never hides or changes a message. Fixed rules on the phone then decide whether to show a message. There is no AI, and nobody at PoopPal reads the log to give advice.

	**Only adults see these messages and questions,** because the sources describe adults. Q4 says what someone from 13 to 17 sees.

	Each message says what the person logged, and then what a named public source says. The app gives no advice of its own. The one exception is R1, which also says to call the local emergency number.

	The app must never say that someone is healthy or sick. If no rule matches, it shows no health message, and it does not say that all is well.

	**Shapes:** \(StoolShape.allCases.map { "\($0.rawValue) \($0.title.lowercased()) (\($0.pictureDescription.lowercased()))" }.joined(separator: "; ")). In this packet, "hard" means types 1 and 2, and "loose" means types 6 and 7.

	**Symptoms that people can choose, with these words and no explanation:** \(Symptom.allCases.map { $0.title.lowercased() }.joined(separator: ", ")).

	**Colors:** \(StoolColor.allCases.map { $0.title.lowercased() }.joined(separator: ", ")). Size never affects a message.

	## Part 1: The ten messages (about 12 minutes)

	The most urgent message is first. Times count back from now.

	\(HealthRule.all.map(\.advice).map(rule).joined(separator: "\n\n"))

	## Part 2: The questions (about 3 minutes)

	The app asks Q1 or Q2 right after someone logs a red or black poop. They stay on the first screen until they are answered, for up to 7 days. The hint under both is: "\(words(#"let hint = "Choose the first answer that fits.""#, in: questions))"

	### Q1. \(words(#"case .red: "What could the red color be?""#, in: questions))

	| Answer | What happens |
	|---|---|
	\(answers(.red))

	\(answerLine)

	### Q2. \(words(#"case .black: "What could the black color be?""#, in: questions))

	| Answer | What happens |
	|---|---|
	\(answers(.black))

	\(answerLine)

	### Q3. \(words(#"title: "Did you log every poop this week?""#, in: questions))

	Under it: "\(words(#"detail: "Your log shows fewer than 3 in the last 7 days.""#, in: questions))" It appears if the log is at least 7 days old and there are fewer than 3 poops in the last 7 days, unless R10 already applies.

	| Answer | What happens |
	|---|---|
	| \(words(#"AnswerButton(title: "Yes, that is all of them")"#, in: questions)) | R10 appears, or R6 with a serious symptom. The app asks again the next day. |
	| \(words(#"AnswerButton(title: "No, some are missing")"#, in: questions)) | No message from this question. The app asks again the next day. |

	\(answerLine)

	### Q4. \(words(#"title: "How old are you?""#, in: gate))

	This is the first screen, once on each phone. The answers are "18 or over", "13 to 17", and "Under 13". With "Under 13", the app does not open.

	From 13 to 17, one card takes the place of the messages R1 to R9 and of Q1 and Q2. R10 and Q3 do not show. The card says: "\(words(#"Text("Tell an adult you trust")"#, in: teenCard)). \(words(#"Text("You logged something that can need a doctor. Show it to a parent or another adult you trust today. If you feel very ill, tell them now, or call your local emergency number.")"#, in: teenCard))"

	\(answerLine)

	## Part 3: Limits that are our judgment (about 4 minutes)

	The sources do not give these numbers. Please check each one.

	| | Our limit | Used in | OK, or change to |
	|---|---|---|---|
	| L1 | A symptom counts for 48 hours | R1, R3, R7, R9 | |
	| L2 | A blood sign counts for 7 days | R1, R2 | |
	| L3 | A symptom counts for 7 days with constipation | R6 | |
	| L4 | "More than 2 days" of diarrhea means the third calendar day | R5 | |
	| L5 | "Per day" means any 24 hours, and the message stays for 48 hours | R4 | |
	| L6 | "A few days" without a brown poop means at least 4 calendar days | R8 | |
	| L7 | "Hard stools" means more than half of the week, and at least two | R10 | |
	| L8 | One hard poop is enough when there is also a serious symptom | R6 | |
	| L9 | One loose poop is enough when there is also a serious symptom | R3 | |

	## Part 4: Cases that show nothing (about 5 minutes)

	The app's own code produced this table. In each case, the person sees **no** health message. Is silence acceptable?

	| Case | The app shows | OK, or change to |
	|---|---|---|
	\(quiet.map { quietRow($0) + " |" }.joined(separator: "\n"))

	The app also has no choice for these, so it can never react to them: vomiting blood, yellow skin, dark urine, pregnancy, an age over 65, a weakened immune system, and current antibiotics. The diarrhea source says that the last four make problems more likely.

	\(answerLine)

	## Part 5: Cases near a limit (about 3 minutes)

	The app's own code produced this table too.

	| Case | The app shows |
	|---|---|
	\(edges.map(row).joined(separator: "\n"))

	\(answerLine)

	## Part 6: When several messages match (about 1 minute)

	- There are five topics: bleeding (R1, R2), loose poops (R3 to R5), constipation (R6, R10), color (R8), and symptoms (R7, R9). Each topic shows only its first match.
	- Only R1 (the emergency) hides a symptom message. With any other message, the person sees both.
	- The screen after a log says "\(words(#"Label("Your log is saved", systemImage"#, in: calm))" and shows the messages that this log helped to cause. R10 does not appear there, only on the first screen.
	- A new poop that causes none of R1 to R9 gets a cheerful drawing and "Logged!", also when R10 applies. A red or black poop never does.

	\(answerLine)

	## Part 7: What we most want to know (about 2 minutes)

	1. Is "seek medical help right away" enough for R2, or do some blood signs need emergency words without faintness or confusion?
	2. Should severe pain with vomiting and no gas say "emergency"? Today R7 shows what the source says about pain and about no gas, and it hides R9 about vomiting.
	3. Should pale poop have a faster rule than other colors?
	4. Should many days without a poop lead to a stronger message than R10?
	5. Do people need an explanation of "high fever", "dehydration", or "confusion" to choose well?
	6. Home and Settings always show this reminder: "PoopPal is a tracker. It does not give medical advice. Talk to a doctor before you make a medical decision." Is it right, or which words would you use?
	7. MedlinePlus says to call the emergency number for sudden confusion. With a loose poop, the person sees R3 and then R7, both with the title "Important health information". Is that enough?
	8. MedlinePlus says to get help right away or call the emergency number for abdominal pain with blood in the stool, or without being able to pass stool. The app does not combine these logs. It shows R2 or R6, and R7 only if the person also logged severe pain. Is that enough?
	9. The titles of R2 to R10 no longer say "Contact a doctor". Do the messages still make clear how urgent they are?
	10. Is anything here unsafe enough that the app must not launch with it?

	Notes: ____________________________________________________________
	"""
}

@main struct Packet {
	static func main() {
		let text = body()
		let code = ["HealthRules", "HealthFacts", "ColorQuestion", "LogResult"].map { read("PoopPal/Health/\($0).swift") }
		let hash = SHA256.hash(data: Data((code + [text]).joined().utf8))
		let version = hash.prefix(5).map { String(format: "%02x", $0) }.joined()
		print("""
		<!-- Made by doctor-review.sh. Do not edit this file. Change the app or doctor-review.swift, and then run the script. -->
		# Health rules for a doctor to review

		**Packet version: `\(version)`.** No doctor has reviewed this version yet, unless a signed copy with the same version exists.

		This should take about 30 minutes. You do not need to read code. Please mark each item **OK** or write a change, and then sign at the end. The item numbers (R1, Q1, L1) make it easy to answer by email.

		\(text)

		## Signature

		I reviewed packet version `\(version)`.

		| | |
		|---|---|
		| Name | |
		| Qualification, license number, and place | |
		| Field, such as family medicine or gastroenterology | |
		| Result | ☐ OK as written ☐ OK after the changes above ☐ Not safe to launch |
		| May PoopPal say in public that you reviewed it? | ☐ No ☐ Yes, with these words: |
		| Date and signature | |
		""")
	}
}
