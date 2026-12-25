import Testing
import UIKit
@testable import PoopPal

struct AppTabTests {
	@Test(arguments: AppTab.allCases)
	func `tab icon exists on this iOS version`(tab: AppTab) {
		#expect(UIImage(systemName: tab.symbol) != nil)
	}
}
