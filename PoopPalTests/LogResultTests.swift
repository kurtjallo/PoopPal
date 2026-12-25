import Foundation
import Testing
@testable import PoopPal

private nonisolated let now = Date(timeIntervalSince1970: 1_798_286_400) // 2026-12-26 12:00 UTC

private nonisolated func poop(
	_ shape: StoolShape = .smoothSnake,
	_ color: StoolColor = .brown,
	cause: ColorCause? = nil,
	hoursAgo: Double = 0,
	_ symptoms: Set<Symptom> = []
) -> LogEntry {
	LogEntry(
		kind: .poop(Poop(shape: shape, size: .medium, color: color, colorCause: cause)),
		occurredAt: now - hoursAgo * 3600,
		timeZone: .gmt,
		symptoms: symptoms
	)
}

private nonisolated func checkIn(_ symptoms: Set<Symptom>, hoursAgo: Double = 0) -> LogEntry {
	LogEntry(kind: .checkIn, occurredAt: now - hoursAgo * 3600, timeZone: .gmt, symptoms: symptoms)
}

private nonisolated func result(_ entry: LogEntry, after history: [LogEntry] = [], loggedEveryPoop: Bool? = nil) -> LogResult {
	LogResult(for: entry, in: history + [entry], now: now, timeZone: .gmt, loggedEveryPoop: loggedEveryPoop)
}

private nonisolated func adviceIDs(_ result: LogResult) -> [Advice.ID] {
	if case .calm(let advice, _) = result { advice.map(\.id) } else { [] }
}

struct LogResultTests {
	@Test func `an ordinary log is celebrated`() {
		#expect(result(poop()) == .celebrate)
		#expect(result(poop(.liquid)) == .celebrate)
		#expect(result(checkIn([.mildPain])) == .celebrate)
	}

	@Test(arguments: [(StoolColor.red, ColorQuestion.red), (.black, .black)])
	func `a red or black poop asks and is never celebrated`(color: StoolColor, question: ColorQuestion) {
		let entry = poop(.smoothSnake, color)
		#expect(result(entry) == .calm(advice: [], question: question))
		#expect(result(entry.answering(.food)) == .calm(advice: [], question: nil))
		#expect(adviceIDs(result(entry.answering(.unknown))) == [.bleeding])
	}

	@Test func `an emergency does not wait for the answer`() {
		let result = result(poop(.smoothSnake, .black), after: [checkIn([.faint], hoursAgo: 5)])
		#expect(adviceIDs(result) == [.bleedingEmergency])
		guard case .calm(_, .black) = result else { Issue.record("The question is missing"); return }
	}

	@Test func `a check-in with severe pain on an empty log shows advice`() {
		#expect(adviceIDs(result(checkIn([.severePain]))) == [.seriousSymptom])
	}

	@Test func `advice about older logs does not stop the celebration`() {
		let history = [poop(.smoothSnake, .black, cause: .unknown, hoursAgo: 48)]
		#expect(result(poop(), after: history) == .celebrate)
	}

	@Test func `a log is not celebrated when the same advice already showed before it`() {
		let sixLoose = (1...6).map { poop(.liquid, hoursAgo: Double($0)) }
		#expect(adviceIDs(result(poop(.mushy), after: sixLoose)) == [.sixLooseInADay])
		let blood = [poop(.smoothSnake, .red, cause: .unknown, hoursAgo: 48)]
		#expect(adviceIDs(result(poop(.smoothSnake, .black, cause: .unknown), after: blood)) == [.bleeding])
		let green = (1...5).map { poop(.smoothSnake, .green, hoursAgo: Double($0) * 24) }
		#expect(adviceIDs(result(poop(.smoothSnake, .green), after: green)) == [.unusualColor])
	}

	/// The dashboard shows only the most urgent message of each topic, so an older symptom hides a lesser one.
	@Test func `advice that the dashboard hides still stops the celebration`() {
		let pain = [checkIn([.severePain], hoursAgo: 24)]
		let log = poop(.smoothSnake, .brown, [.vomiting])
		#expect(checkHealth(pain + [log], now: now, timeZone: .gmt).advice.map(\.id) == [.seriousSymptom])
		#expect(adviceIDs(result(log, after: pain)) == [.symptomToMention])
	}

	@Test func `an older message about blood does not appear after a log that did not cause it`() {
		let blood = [poop(.smoothSnake, .red, cause: .unknown, hoursAgo: 48)]
		#expect(adviceIDs(result(checkIn([.severePain]), after: blood)) == [.seriousSymptom])
	}

	@Test func `a less urgent message never replaces the urgent one that this log causes`() {
		let blood = poop(.smoothSnake, .red, cause: .unknown, hoursAgo: 48)
		let green = (1...5).map { poop(.smoothSnake, .green, hoursAgo: Double($0) * 24) }
		let result = result(poop(.smoothSnake, .green, [.severePain]), after: green + [blood])
		#expect(adviceIDs(result) == [.seriousSymptom, .unusualColor])
	}

	@Test func `information about constipation alone does not stop the celebration`() {
		let entry = poop(.pebbles)
		let history = [poop(.pebbles, hoursAgo: 24)]
		#expect(checkHealth(history + [entry], now: now, timeZone: .gmt).advice.map(\.id) == [.constipation])
		#expect(result(entry, after: history) == .celebrate)
	}

	@Test func `an old log is not blamed for new advice`() {
		let march = checkIn([.severePain], hoursAgo: 24 * 200)
		#expect(result(march, after: [checkIn([.severePain])]) == .celebrate)
	}

	/// Every rule that says to contact a doctor must be reachable from the log that caused it.
	@Test(arguments: [
		(Advice.ID.bleedingEmergency, poop(.smoothSnake, .black, [.faint]), []),
		(.bleeding, poop(.smoothSnake, .brown, [.visibleBlood]), []),
		(.looseWithSymptoms, poop(.liquid, .brown, [.vomiting]), []),
		(.looseThreeDays, poop(.mushy), [poop(.mushy, hoursAgo: 24), poop(.liquid, hoursAgo: 48)]),
		(.constipationWithSymptoms, poop(.pebbles, .brown, [.fever]), []),
		(.symptomToMention, checkIn([.weightLoss]), []),
	] as [(Advice.ID, LogEntry, [LogEntry])])
	func `advice replaces the celebration`(id: Advice.ID, entry: LogEntry, history: [LogEntry]) {
		#expect(adviceIDs(result(entry, after: history)).contains(id))
	}
}
