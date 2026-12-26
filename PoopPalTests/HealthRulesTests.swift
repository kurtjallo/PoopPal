import Foundation
import Testing
@testable import PoopPal

private let now = Date(timeIntervalSince1970: 1_798_286_400) // 2026-12-26 12:00 UTC

private func hours(_ count: Double) -> TimeInterval { count * 3600 }
private func days(_ count: Double) -> TimeInterval { count * 86_400 }

private func poop(
	_ shape: StoolShape = .smoothSnake,
	_ color: StoolColor = .brown,
	cause: ColorCause? = nil,
	ago: TimeInterval = 0,
	_ symptoms: Set<Symptom> = [],
	in timeZone: TimeZone = .gmt
) -> LogEntry {
	LogEntry(
		kind: .poop(Poop(shape: shape, size: .medium, color: color, colorCause: cause)),
		occurredAt: now - ago,
		timeZone: timeZone,
		symptoms: symptoms
	)
}

private func checkIn(_ symptoms: Set<Symptom>, ago: TimeInterval = 0) -> LogEntry {
	LogEntry(kind: .checkIn, occurredAt: now - ago, timeZone: .gmt, symptoms: symptoms)
}

private func check(_ entries: [LogEntry], loggedEveryPoop: Bool? = nil) -> HealthCheck {
	checkHealth(entries, now: now, timeZone: .gmt, loggedEveryPoop: loggedEveryPoop)
}

private func ids(_ entries: [LogEntry], loggedEveryPoop: Bool? = nil) -> [Advice.ID] {
	check(entries, loggedEveryPoop: loggedEveryPoop).advice.map(\.id)
}

struct HealthTableTests {
	@Test func `rows are listed from most to least urgent`() {
		let urgencies = HealthRule.all.map(\.advice.urgency)
		#expect(urgencies == urgencies.sorted(by: >))
	}

	@Test func `every row has the urgency from the design`() {
		let urgencies = Dictionary(uniqueKeysWithValues: HealthRule.all.map { ($0.advice.id, $0.advice.urgency) })
		#expect(urgencies == [
			.bleedingEmergency: .emergency,
			.bleeding: .rightAway,
			.looseWithSymptoms: .rightAway,
			.sixLooseInADay: .rightAway,
			.looseThreeDays: .rightAway,
			.constipationWithSymptoms: .rightAway,
			.seriousSymptom: .rightAway,
			.unusualColor: .soon,
			.symptomToMention: .soon,
			.constipation: .information,
		])
	}

	@Test(arguments: HealthRule.all.flatMap(\.advice.messages))
	func `every message says what was logged, and then what a named source says`(message: SourcedMessage) {
		#expect(message.logged.hasPrefix("You "))
		#expect(!message.logged.contains("doctor"))
		#expect(message.says.contains("\(message.source.name), "))
		#expect(message.says.contains(" says "))
	}

	@Test(arguments: HealthRule.all.flatMap(\.advice.messages))
	func `every link opens a page of a trusted source`(message: SourcedMessage) {
		let hosts = ["NIDDK": "www.niddk.nih.gov", "MedlinePlus": "medlineplus.gov", "Cleveland Clinic": "my.clevelandclinic.org"]
		#expect(message.source.url.scheme == "https")
		#expect(message.source.url.host() == hosts[message.source.name])
	}

	/// Without its own message, a symptom would show an empty card.
	@Test func `every symptom of the symptoms topic has one message`() {
		func symptoms(_ id: Advice.ID) -> [Symptom?] {
			HealthRule.all.filter { $0.advice.id == id }.flatMap(\.advice.messages).map(\.symptom)
		}
		#expect(symptoms(.seriousSymptom).count == Set<Symptom>.seriousAlone.count)
		#expect(Set(symptoms(.seriousSymptom)) == Set(Set<Symptom>.seriousAlone.map(Optional.some)))
		#expect(symptoms(.symptomToMention).count == Set<Symptom>.worthMentioning.count)
		#expect(Set(symptoms(.symptomToMention)) == Set(Set<Symptom>.worthMentioning.map(Optional.some)))
	}

	@Test func `the emergency message names no country's number`() throws {
		let advice = try #require(HealthRule.all.first { $0.advice.urgency == .emergency }?.advice)
		let message = try #require(advice.messages.first)
		#expect(message.logged.contains("Call your local emergency number now."))
		#expect((message.logged + message.says).filter(\.isNumber).isEmpty)
	}
}

struct HealthEverydayTests {
	@Test func `an empty history shows nothing`() {
		#expect(check([]) == HealthCheck(advice: [], questions: []))
	}

	@Test(arguments: StoolShape.allCases)
	func `one brown poop of any shape shows nothing`(shape: StoolShape) {
		#expect(check([poop(shape)]) == HealthCheck(advice: [], questions: []))
	}

	@Test(arguments: [StoolColor.green, .yellow, .pale])
	func `one poop of another color shows nothing`(color: StoolColor) {
		#expect(check([poop(.smoothSnake, color)]) == HealthCheck(advice: [], questions: []))
	}

	@Test func `a daily brown poop with mild symptoms shows nothing`() {
		let entries = (0..<30).map { poop(ago: days(Double($0)), [.straining, .unfinished, .mildPain]) }
		#expect(check(entries) == HealthCheck(advice: [], questions: []))
	}
}

struct HealthBleedingTests {
	@Test(arguments: [Symptom.visibleBlood, .tarry])
	func `a blood sign shows advice for a poop and for a check-in`(symptom: Symptom) {
		#expect(ids([poop(.smoothSnake, .brown, [symptom])]) == [.bleeding])
		#expect(ids([checkIn([symptom])]) == [.bleeding])
	}

	@Test(arguments: [StoolColor.red, .black])
	func `an unknown cause is a possible warning`(color: StoolColor) {
		#expect(ids([poop(.smoothSnake, color, cause: .unknown)]) == [.bleeding])
	}

	/// A period does not explain blood in a poop.
	@Test(arguments: StoolColor.allCases, [nil] + ColorCause.allCases)
	func `a period never changes a question or a warning`(color: StoolColor, cause: ColorCause?) {
		let now = Date(timeIntervalSince1970: 1_798_804_800)
		for symptoms: Set<Symptom> in [[], [.visibleBlood], [.faint], [.severePain, .vomiting]] {
			for shape in [StoolShape.pebbles, .liquid] {
				var entry = LogEntry(
					kind: .poop(Poop(shape: shape, size: .medium, color: color, colorCause: cause)),
					occurredAt: now, timeZone: .gmt, symptoms: symptoms
				)
				let before = checkHealth([entry], now: now, timeZone: .gmt)
				entry.isOnPeriod = true
				#expect(checkHealth([entry], now: now, timeZone: .gmt) == before)
			}
		}
	}

	@Test(arguments: [StoolColor.red, .black], [ColorCause.food, .medicine])
	func `an explained color stays quiet and does not make faintness an emergency`(color: StoolColor, cause: ColorCause) {
		#expect(check([poop(.smoothSnake, color, cause: cause)]) == HealthCheck(advice: [], questions: []))
		#expect(ids([poop(.smoothSnake, color, cause: cause, [.faint])]) == [.seriousSymptom])
	}

	@Test func `a food cause does not hide logged blood`() {
		#expect(ids([poop(.smoothSnake, .red, cause: .food, [.visibleBlood])]) == [.bleeding])
	}

	@Test func `a blood sign counts for exactly 7 days`() {
		#expect(ids([checkIn([.visibleBlood], ago: days(7))]) == [.bleeding])
		#expect(ids([checkIn([.visibleBlood], ago: days(7) + 1)]).isEmpty)
	}

	@Test(arguments: [Symptom.faint, .confusion])
	func `faint or confused makes it an emergency and hides the lesser message`(symptom: Symptom) {
		#expect(ids([poop(.smoothSnake, .brown, [.visibleBlood, symptom])]) == [.bleedingEmergency])
		#expect(ids([poop(.smoothSnake, .black, cause: .unknown, ago: days(3)), checkIn([symptom])]) == [.bleedingEmergency])
	}

	@Test func `an emergency does not wait for the color answer`() {
		let result = check([poop(.smoothSnake, .red, [.faint])])
		#expect(result.advice.map(\.id) == [.bleedingEmergency])
		#expect(result.questions.count == 1)
	}

	@Test func `faintness counts for exactly 48 hours`() {
		let blood = poop(.smoothSnake, .brown, [.visibleBlood])
		#expect(ids([blood, checkIn([.faint], ago: hours(48))]) == [.bleedingEmergency])
		#expect(ids([blood, checkIn([.faint], ago: hours(48) + 1)]) == [.bleeding])
	}

	@Test func `many blood logs show one message`() {
		#expect(ids((0..<10).map { poop(ago: hours(Double($0)), [.visibleBlood]) }) == [.bleeding])
	}
}

/// The card with the page about this symptom, if there is one. It also shows next to the message about a poop.
private nonisolated func symptomCard(_ symptom: Symptom) -> [Advice.ID] {
	if Set<Symptom>.seriousAlone.contains(symptom) { return [.seriousSymptom] }
	return Set<Symptom>.worthMentioning.contains(symptom) ? [.symptomToMention] : []
}

struct HealthLooseTests {
	/// The first and last logs are `span` apart, and the last one is now.
	private func loose(_ count: Int, over span: TimeInterval) -> [LogEntry] {
		(0..<count).map { poop($0.isMultiple(of: 2) ? .liquid : .mushy, ago: span * Double($0) / Double(count - 1)) }
	}

	@Test func `six loose poops in 24 hours, but not five`() {
		#expect(ids(loose(6, over: hours(10))) == [.sixLooseInADay])
		#expect(ids(loose(5, over: hours(10))).isEmpty)
	}

	@Test func `exactly 24 hours apart counts, and one second more does not`() {
		#expect(ids(loose(6, over: hours(24))) == [.sixLooseInADay])
		#expect(ids(loose(6, over: hours(24) + 1)).isEmpty)
	}

	@Test func `soft blobs do not count as loose`() {
		#expect(ids(loose(5, over: hours(10)) + [poop(.softBlobs)]).isEmpty)
	}

	@Test func `six loose poops stop counting after 48 hours`() {
		func shifted(_ ago: TimeInterval) -> [LogEntry] {
			(0..<6).map { poop(.liquid, ago: ago + hours(Double($0))) }
		}
		#expect(ids(shifted(hours(48))) == [.sixLooseInADay])
		#expect(ids(shifted(hours(48) + 1)).isEmpty)
	}

	@Test func `loose on 3 days in a row, but not on 2 days or with a gap`() {
		func onDays(_ daysAgo: [Double]) -> [LogEntry] { daysAgo.map { poop(.mushy, ago: days($0)) } }
		#expect(ids(onDays([0, 1, 2])) == [.looseThreeDays])
		#expect(ids(onDays([1, 2, 3])) == [.looseThreeDays])
		#expect(ids(onDays([0, 1])).isEmpty)
		#expect(ids(onDays([0, 1, 3])).isEmpty)
		#expect(ids(onDays([2, 3, 4])).isEmpty)
	}

	@Test func `days change at midnight where you logged`() throws {
		// 23:59 on day 1, noon on day 2, and 00:01 on day 3 in New York.
		let newYork = try #require(TimeZone(identifier: "America/New_York"))
		let entries = [
			poop(.mushy, ago: hours(31) + 60, in: newYork), // 2026-12-24 23:59
			poop(.mushy, ago: hours(19), in: newYork), // 2026-12-25 12:00
			poop(.mushy, ago: hours(7) - 60, in: newYork), // 2026-12-26 00:01
		]
		#expect(entries.map(\.localDay.text) == ["2026-12-24", "2026-12-25", "2026-12-26"])
		#expect(checkHealth(entries, now: now, timeZone: newYork).advice.map(\.id) == [.looseThreeDays])

		// The same moments cover only 2 days in UTC.
		let inUTC = entries.map { LogEntry(kind: $0.kind, occurredAt: $0.occurredAt, timeZone: .gmt) }
		#expect(ids(inUTC).isEmpty)
	}

	@Test func `advice survives travel to an earlier time zone`() throws {
		let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
		let losAngeles = try #require(TimeZone(identifier: "America/Los_Angeles"))
		let entries = [0, 1, 2].map { poop(.liquid, ago: days($0), in: tokyo) }
		#expect(checkHealth(entries, now: now, timeZone: losAngeles).advice.map(\.id) == [.looseThreeDays])
	}

	@Test(arguments: [Symptom.highFever, .severePain, .vomiting, .dehydration, .faint, .confusion])
	func `one loose poop with a serious symptom shows advice`(symptom: Symptom) {
		#expect(ids([poop(.liquid, .brown, [symptom])]) == [.looseWithSymptoms] + symptomCard(symptom))
		#expect(ids([poop(.mushy, ago: hours(48)), checkIn([symptom])]) == [.looseWithSymptoms] + symptomCard(symptom))
		#expect(!ids([poop(.mushy, ago: hours(48) + 1), checkIn([symptom])]).contains(.looseWithSymptoms))
		#expect(!ids([poop(.softBlobs, .brown, [symptom])]).contains(.looseWithSymptoms))
	}

	@Test(arguments: [Symptom.fever, .mildPain, .straining])
	func `one loose poop with a mild symptom shows nothing`(symptom: Symptom) {
		#expect(ids([poop(.liquid, .brown, [symptom])]).isEmpty)
	}

	@Test func `overlapping loose rules show one message`() {
		let entries = [0, 1, 2].flatMap { day in
			(0..<6).map { poop(.liquid, ago: days(day) + hours(Double($0)), [.vomiting]) }
		}
		#expect(ids(entries) == [.looseWithSymptoms, .symptomToMention])
	}
}

struct HealthConstipationTests {
	private let history = poop(ago: days(7) + 1)

	@Test func `mostly hard poops show tips, but half or one does not`() {
		#expect(ids([poop(.pebbles), poop(.lumpyLog), poop()]) == [.constipation])
		#expect(ids([poop(.pebbles), poop(.lumpyLog), poop(), poop()]).isEmpty)
		#expect(ids([poop(.pebbles)]).isEmpty)
	}

	@Test func `hard poops older than 7 days do not count`() {
		#expect(ids([poop(.pebbles, ago: days(7)), poop(.pebbles)]) == [.constipation])
		#expect(ids([poop(.pebbles, ago: days(7) + 1), poop(.pebbles)]).isEmpty)
	}

	@Test(arguments: [
		Symptom.severePain, .vomiting, .fever, .highFever,
		.lowerBackPain, .weightLoss, .cannotPassGas,
	])
	func `a hard poop with a serious symptom replaces the tips`(symptom: Symptom) {
		#expect(ids([poop(.pebbles, .brown, [symptom])]) == [.constipationWithSymptoms] + symptomCard(symptom))
		#expect(ids([poop(.pebbles), poop(.pebbles), checkIn([symptom], ago: days(7))]) == [.constipationWithSymptoms])
		#expect(ids([poop(.pebbles), poop(.pebbles), checkIn([symptom], ago: days(7) + 1)]) == [.constipation])
		#expect(!ids([poop(), checkIn([symptom])]).contains(.constipationWithSymptoms))
	}

	@Test func `blood with constipation shows both messages`() {
		#expect(ids([poop(.pebbles, .brown, [.visibleBlood])]) == [.bleeding, .constipationWithSymptoms])
	}

	@Test func `few poops ask a question before any advice`() {
		let entries = [history, poop(), poop()]
		#expect(check(entries) == HealthCheck(advice: [], questions: [.loggedEveryPoop]))
		#expect(check(entries, loggedEveryPoop: false) == HealthCheck(advice: [], questions: []))
		#expect(ids(entries, loggedEveryPoop: true) == [.constipation])
		#expect(check(entries, loggedEveryPoop: true).questions.isEmpty)
	}

	@Test func `confirmed few poops with a check-in symptom show the warning`() {
		#expect(ids([history, checkIn([.cannotPassGas])], loggedEveryPoop: true) == [.constipationWithSymptoms, .seriousSymptom])
	}

	@Test func `three poops in 7 days ask nothing`() {
		let entries = [history, poop(), poop(), poop(ago: days(7))]
		#expect(check(entries) == HealthCheck(advice: [], questions: []))
		#expect(ids(entries, loggedEveryPoop: true).isEmpty)
	}

	@Test func `a check-in is not a poop`() {
		#expect(check([history, poop(), poop(), checkIn([.mildPain])]).questions == [.loggedEveryPoop])
	}

	@Test func `new users are not asked until they have 7 days of history`() {
		#expect(check([poop(ago: days(7) - 1)]).questions.isEmpty)
		#expect(ids([poop(ago: days(7) - 1)], loggedEveryPoop: true).isEmpty)
		#expect(check([poop(ago: days(7))]).questions == [.loggedEveryPoop])
	}

	@Test func `hard poops that already show tips do not ask as well`() {
		#expect(check([history, poop(.pebbles), poop(.pebbles)]).questions.isEmpty)
	}
}

struct HealthColorTests {
	private func green(_ daysAgo: [Double]) -> [LogEntry] {
		daysAgo.map { poop(.smoothSnake, .green, ago: days($0)) }
	}

	@Test func `another color for more than 3 days, but not for 3 days`() {
		#expect(ids(green([0, 1, 2, 3])) == [.unusualColor])
		#expect(ids(green([0, 1, 2])).isEmpty)
	}

	@Test func `different colors count together`() {
		let colors: [StoolColor] = [.green, .yellow, .pale, .green]
		let entries = colors.enumerated().map { poop(.smoothSnake, $1, ago: days(Double($0))) }
		#expect(ids(entries) == [.unusualColor])
	}

	@Test func `a brown poop ends the stretch`() {
		#expect(ids(green([0, 1, 3, 4]) + [poop(ago: days(2))]).isEmpty)
		#expect(ids(green([1, 2, 3, 4]) + [poop()]).isEmpty)
	}

	@Test func `pooping every third day still counts, and a longer gap does not`() {
		#expect(ids(green([0, 3])) == [.unusualColor])
		#expect(ids(green([0, 4])).isEmpty)
	}

	@Test func `an old stretch stops counting`() {
		#expect(ids(green([3, 4, 5, 6])) == [.unusualColor])
		#expect(ids(green([4, 5, 6, 7])).isEmpty)
	}

	@Test func `explained logs neither count nor end the stretch`() {
		let explained = [0.0, 1, 2, 3].map { poop(.smoothSnake, .black, cause: .medicine, ago: days($0)) }
		#expect(ids(explained).isEmpty)
		#expect(ids(green([0, 1, 3]) + [explained[2]]) == [.unusualColor])
	}
}

struct HealthSymptomTests {
	@Test(arguments: [Symptom.severePain, .cannotPassGas, .faint, .confusion, .dehydration, .highFever])
	func `a serious symptom alone shows advice for exactly 48 hours`(symptom: Symptom) {
		#expect(check([checkIn([symptom])]) == HealthCheck(advice: [advice(.seriousSymptom, for: symptom)], questions: []))
		#expect(ids([checkIn([symptom], ago: hours(48))]) == [.seriousSymptom])
		#expect(ids([checkIn([symptom], ago: hours(48) + 1)]).isEmpty)
	}

	@Test(arguments: [Symptom.vomiting, .weightLoss])
	func `vomiting or weight loss alone shows advice for exactly 48 hours`(symptom: Symptom) {
		#expect(check([checkIn([symptom])]) == HealthCheck(advice: [advice(.symptomToMention, for: symptom)], questions: []))
		#expect(ids([checkIn([symptom], ago: hours(48))]) == [.symptomToMention])
		#expect(ids([checkIn([symptom], ago: hours(48) + 1)]).isEmpty)
	}

	@Test(arguments: [Symptom.mildPain, .straining, .unfinished])
	func `a mild symptom alone shows nothing`(symptom: Symptom) {
		#expect(check([checkIn([symptom])]) == HealthCheck(advice: [], questions: []))
	}

	@Test func `the card has a message for each symptom of the last 48 hours`() {
		let entries = [checkIn([.highFever, .vomiting]), checkIn([.confusion], ago: hours(48)), checkIn([.faint], ago: hours(48) + 1)]
		#expect(check(entries).advice.flatMap(\.messages).map(\.symptom) == [.confusion, .highFever])
	}

	@Test func `both kinds of symptom show only the more urgent message`() {
		#expect(ids([checkIn([.severePain, .vomiting])]) == [.seriousSymptom])
	}

	@Test func `only an emergency hides the symptom message`() {
		#expect(ids([checkIn([.visibleBlood, .faint, .highFever])]) == [.bleedingEmergency])
		#expect(ids([poop(.liquid, .brown, [.confusion])]) == [.looseWithSymptoms, .seriousSymptom])
		#expect(ids([poop(.pebbles, .brown, [.severePain])]) == [.constipationWithSymptoms, .seriousSymptom])
		#expect(ids([checkIn([.visibleBlood, .vomiting])]) == [.bleeding, .symptomToMention])
	}

	@Test func `a color message does not hide the symptom message`() {
		#expect(ids(greenFor4Days + [checkIn([.vomiting])]) == [.unusualColor, .symptomToMention])
	}

	@Test func `a less urgent message does not hide the symptom message`() {
		#expect(ids(greenFor4Days + [checkIn([.severePain])]) == [.seriousSymptom, .unusualColor])
		// Confusion is not a constipation symptom, so the tips still show.
		#expect(ids([poop(.pebbles), poop(.pebbles), checkIn([.confusion])]) == [.seriousSymptom, .constipation])
	}

	@Test func `an unanswered color does not hide the symptom message`() {
		let result = check([poop(.smoothSnake, .red, [.severePain])])
		#expect(result.advice.map(\.id) == [.seriousSymptom])
		#expect(result.questions.count == 1)
	}

	private let greenFor4Days = (0..<4).map { poop(.smoothSnake, .green, ago: days(Double($0))) }

	private func advice(_ id: Advice.ID, for symptom: Symptom) -> Advice {
		var advice = HealthRule.all.first { $0.advice.id == id }!.advice
		advice.messages.removeAll { $0.symptom != symptom }
		return advice
	}
}

struct HealthChangeTests {
	@Test func `editing a log changes the advice`() throws {
		var entry = poop(.smoothSnake, .red, cause: .unknown)
		#expect(ids([entry]) == [.bleeding])
		var edited = try #require(entry.poop)
		edited.color = .brown
		entry.kind = .poop(edited)
		#expect(check([entry]) == HealthCheck(advice: [], questions: []))
	}

	@Test func `deleting a log removes its advice`() {
		var entries = (0..<6).map { poop(.liquid, ago: hours(Double($0))) }
		#expect(ids(entries) == [.sixLooseInADay])
		entries.remove(at: 3)
		#expect(ids(entries).isEmpty)
	}

	@Test func `advice comes most urgent first, whatever the log order`() {
		let entries = [
			poop(.pebbles, .green, ago: days(3)),
			poop(.pebbles, .green, ago: days(2)),
			poop(.pebbles, .green, ago: days(1)),
			poop(.liquid, .green, [.vomiting]),
			checkIn([.visibleBlood, .faint]),
		]
		let expected: [Advice.ID] = [.bleedingEmergency, .looseWithSymptoms, .constipationWithSymptoms, .unusualColor]
		#expect(ids(entries) == expected)
		#expect(ids(entries.reversed()) == expected)
	}

	@Test func `a log dated a minute ahead still counts`() {
		#expect(ids([poop(ago: -60, [.visibleBlood])]) == [.bleeding])
	}
}

struct HealthColorQuestionTests {
	@Test func `red and black ask, and other colors do not`() {
		let questions = StoolColor.allCases.map { ColorQuestion(for: poop(.smoothSnake, $0)) }
		#expect(questions == [nil, nil, nil, .red, .black, nil])
		#expect(ColorQuestion(for: checkIn([.mildPain])) == nil)
	}

	@Test(arguments: [StoolColor.red, .black])
	func `an unanswered color asks instead of warning`(color: StoolColor) throws {
		let entry = poop(.smoothSnake, color)
		let question = try #require(ColorQuestion(for: entry))
		#expect(check([entry]) == HealthCheck(advice: [], questions: [.color(question, entryID: entry.id)]))
	}

	@Test func `the newest log is asked about first, and logs older than 7 days are not`() {
		let entries = [
			poop(.smoothSnake, .red, ago: days(7) + 1),
			poop(.smoothSnake, .red, ago: days(1)),
			poop(.smoothSnake, .black),
			poop(ago: hours(2)),
		]
		#expect(check(entries).questions == [
			.color(.black, entryID: entries[2].id),
			.color(.red, entryID: entries[1].id),
		])
	}

	private nonisolated static let recorded: [(StoolColor, ColorAnswer, ColorCause?, Set<Symptom>)] = [
		(.red, .blood, nil, [.visibleBlood]),
		(.red, .food, .food, []),
		(.red, .unknown, .unknown, []),
		(.black, .tarry, nil, [.tarry]),
		(.black, .medicine, .medicine, []),
		(.black, .food, .food, []),
		(.black, .unknown, .unknown, []),
	]

	@Test(arguments: recorded)
	func `each answer is recorded and ends the question`(
		color: StoolColor, answer: ColorAnswer, cause: ColorCause?, symptoms: Set<Symptom>
	) throws {
		let before = poop(.smoothSnake, color, [.straining])
		#expect(try #require(ColorQuestion(for: before)).answers.contains(answer))
		let after = before.answering(answer)
		#expect(after.id == before.id)
		#expect(after.poop?.colorCause == cause)
		#expect(after.symptoms == symptoms.union([.straining]))
		#expect(ColorQuestion(for: after) == nil)
		#expect(ids([after]) == (cause == .food || cause == .medicine ? [] : [.bleeding]))
	}

	@Test func `an answer never removes logged blood`() {
		let entry = poop(.smoothSnake, .red, [.visibleBlood]).answering(.food)
		#expect(entry.symptoms == [.visibleBlood])
		#expect(ids([entry]) == [.bleeding])
	}

	@Test func `a new color drops the old answer`() throws {
		var changed = try #require(poop(.smoothSnake, .red, cause: .food).poop)
		changed.color = .red
		#expect(changed.colorCause == .food)
		changed.color = .black
		#expect(changed.colorCause == nil)
	}

	@Test func `I don't know survives encoding`() throws {
		let entry = poop(.smoothSnake, .red).answering(.unknown)
		let copy = try JSONDecoder().decode(LogEntry.self, from: JSONEncoder().encode(entry))
		#expect(copy.poop?.colorCause == .unknown)
	}
}
