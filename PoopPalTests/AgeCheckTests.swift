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
		#expect(check.result(for: answer, wasRefused: false) == expected)
	}

	@Test func `after a refusal, only Apple or a place without such a law opens the app`() {
		#expect(AgeCheck.noAnswer.result(for: .adult, wasRefused: true) == .notShared)
		#expect(AgeCheck.age(from: 18).result(for: .adult, wasRefused: true) == .open(.adult))
		#expect(AgeCheck.notNeeded.result(for: .adult, wasRefused: true) == .open(.adult))
	}

	/// The simulator has no Apple Account in a place with such a law.
	@Test func `nobody is asked where no law needs it`() async {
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
