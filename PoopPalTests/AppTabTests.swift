import Testing
@testable import PoopPal

struct AppTabTests {
	@Test func `the app has four tabs`() {
		#expect(AppTab.allCases.map(\.title) == ["Home", "Tracker", "Friends", "Settings"])
	}
}
