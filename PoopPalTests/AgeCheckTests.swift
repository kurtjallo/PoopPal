import Foundation
import Testing
@testable import PoopPal

struct AgeCheckTests {
	@Test(arguments: [
		(.age(from: 18), .adult, .open(.adult)),
		(.age(from: 18), .teen, .open(.teen)),
		(.age(from: 16), .adult, .open(.teen)),
		(.age(from: 13), .teen, .open(.teen)),
		(.age(from: 0), .adult, .tooYoung),
		(.age(from: nil), .teen, .tooYoung),
		(.notShared, .adult, .notShared),
		(.noAnswer, .adult, .open(.adult)),
		(.notNeeded, .teen, .open(.teen)),
	] as [(AgeCheck, AgeGroup, AgeCheck.Result)])
	func `the younger of the two answers counts`(check: AgeCheck, answer: AgeGroup, expected: AgeCheck.Result) {
		#expect(check.result(for: answer, before: nil) == expected)
	}

	@Test(arguments: [(.adult, .open(.adult)), (.teen, .open(.teen)), (.refused, .notShared), (nil, .open(.adult))] as [(AgeCheck.Said?, AgeCheck.Result)])
	func `a lost connection does not undo what Apple said before`(before: AgeCheck.Said?, expected: AgeCheck.Result) {
		#expect(AgeCheck.noAnswer.result(for: .adult, before: before) == expected)
		#expect(AgeCheck.noAnswer.said(before: before) == before)
	}

	@Test func `a new answer, or a place without such a law, replaces it`() {
		for before in [AgeCheck.Said.teen, .refused] {
			#expect(AgeCheck.age(from: 18).result(for: .adult, before: before) == .open(.adult))
			#expect(AgeCheck.age(from: 18).said(before: before) == .adult)
			#expect(AgeCheck.notNeeded.result(for: .adult, before: before) == .open(.adult))
			#expect(AgeCheck.notNeeded.said(before: before) == nil)
		}
		#expect(AgeCheck.age(from: 16).said(before: .adult) == .teen)
		#expect(AgeCheck.age(from: 0).said(before: nil) == .refused)
		#expect(AgeCheck.notShared.said(before: nil) == .refused)
	}

	/// Compares no times, because a busy computer can stop for half a minute. Without the limit, this never ends.
	@Test(.timeLimit(.minutes(5))) func `a call that answers too late does not keep anyone waiting`() async {
		let (signal, end) = AsyncStream.makeStream(of: Never.self)
		let late = await AgeCheck.answer(within: .milliseconds(50)) {
			// Like Apple's call, this ignores being cancelled. It ends only after the app went on.
			await Task.detached { for await _ in signal {} }.value
			return 7
		}
		#expect(late == nil)
		end.finish()
		#expect(await AgeCheck.answer(within: .seconds(300)) { 7 } == 7)
	}

	/// The simulator has no Apple Account in a place with such a law.
	@Test(.timeLimit(.minutes(1))) func `nobody is asked where no law needs it`() async {
		#expect([.notNeeded, .noAnswer].contains(await AgeCheck.ask()))
	}

	// MARK: From 13 to 17

	private let now = Date(timeIntervalSince1970: 1_798_286_400)

	private func needsAnAdult(_ shape: StoolShape = .smoothSnake, _ color: StoolColor = .brown, _ symptoms: Set<Symptom> = []) -> Bool {
		let log = LogEntry(kind: .poop(Poop(shape: shape, size: .medium, color: color)), occurredAt: now, timeZone: .gmt, symptoms: symptoms)
		let result = LogResult(for: log, in: [log], now: now, timeZone: .gmt, loggedEveryPoop: nil)
		let home = checkHealth([log], now: now, timeZone: .gmt)
		// Home and the page after the log must agree.
		#expect(result.needsAnAdult == home.needsAnAdult)
		return result.needsAnAdult
	}

	@Test func `a teenager who logs something serious is told to talk to an adult`() {
		#expect(needsAnAdult(.smoothSnake, .brown, [.visibleBlood]))
		#expect(needsAnAdult(.smoothSnake, .brown, [.highFever]))
		#expect(needsAnAdult(.smoothSnake, .red))
		#expect(needsAnAdult(.smoothSnake, .black))
	}

	@Test func `a usual log needs nobody`() {
		#expect(!needsAnAdult())
		#expect(!needsAnAdult(.pebbles))
	}

	@Test func `a teenager has no Friends tab`() {
		#expect(AppTab.shown(for: .teen) == [.home, .tracker, .settings])
		#expect(AppTab.shown(for: .adult) == AppTab.allCases)
	}
}
