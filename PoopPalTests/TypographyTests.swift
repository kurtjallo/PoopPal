import SwiftUI
import Testing
import UIKit
@testable import PoopPal

struct TypographyTests {
	@Test func `the typeface of the logo is in the app, with its license`() {
		#expect(UIFont(name: Font.balooName, size: 20) != nil)
		#expect(Bundle.main.url(forResource: "Baloo2-OFL", withExtension: "txt") != nil)
		#expect(Bundle.main.url(forResource: "GoogleSans-OFL", withExtension: "txt") != nil)
	}

	@Test func `the typeface of the Google button has every letter that the button needs`() throws {
		let font = try #require(UIFont(name: Font.googleName, size: 20))
		let letters = Array("Continue with Google".utf16)
		var glyphs = [CGGlyph](repeating: 0, count: letters.count)
		#expect(CTFontGetGlyphsForCharacters(font, letters, &glyphs, letters.count))
	}

	/// The typeface has Latin and Devanagari letters. Other names need a letter from a system font.
	@Test(arguments: ["Zoë", "Анна", "小明", "Łukasz", "अमित", "محمد", "🦫"])
	func `names in other writing systems show`(name: String) throws {
		let font = try #require(UIFont(name: Font.balooName, size: 20))
		let line = CTLineCreateWithAttributedString(NSAttributedString(string: name, attributes: [.font: font]))
		for run in CTLineGetGlyphRuns(line) as! [CTRun] {
			var glyphs = [CGGlyph](repeating: 0, count: CTRunGetGlyphCount(run))
			CTRunGetGlyphs(run, CFRange(), &glyphs)
			#expect(!glyphs.contains(0))
			let attributes = CTRunGetAttributes(run) as! [CFString: Any]
			let used = CTFontCopyPostScriptName(attributes[kCTFontAttributeName] as! CTFont) as String
			#expect(used != "LastResort")
		}
	}
}
