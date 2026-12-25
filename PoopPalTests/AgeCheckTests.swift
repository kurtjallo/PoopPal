import Testing
@testable import PoopPal

struct AgeCheckTests {
	@Test(arguments: [(18, .adult), (21, .adult), (16, .under18), (0, .under18), (nil, .under18)] as [(Int?, AgeCheck)])
	func `only a range that starts at 18 or later is an adult`(lowestAge: Int?, expected: AgeCheck) {
		#expect(AgeCheck(lowestAge: lowestAge) == expected)
	}

	@Test func `someone under 18, or who did not share it, stays outside`() {
		#expect(AgeCheck.allCases.filter { !$0.opensApp } == [.under18, .notShared])
	}

	@Test func `without an answer from Apple the app opens, but asks again next time`() {
		#expect(AgeCheck.allCases.filter { $0.opensApp && !$0.isFinal } == [.noAnswer])
	}

	/// The simulator has no Apple Account in a place with such a law.
	@Test func `nobody is asked where no law needs it`() async {
		#expect(await AgeCheck.ask() == .notNeeded)
	}
}
