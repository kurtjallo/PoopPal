import SwiftUI
import Testing
import UIKit
@testable import PoopPal

struct ContrastTests {
	@Test(arguments: [UIUserInterfaceStyle.light, .dark])
	func `text is readable on every background`(style: UIUserInterfaceStyle) {
		for background in [UIColor.screen, .card, .actionSoft, .sunSoft, .adviceSoft] {
			for text in [UIColor.cocoa, .mutedText, .action] {
				#expect(contrast(text, background, style) >= 4.5)
			}
		}
		for background in [UIColor.screen, .card] {
			#expect(contrast(.danger, background, style) >= 4.5)
		}
	}

	/// The purple header is not here, because its only text is in the white bubble.
	@Test(arguments: [UIUserInterfaceStyle.light, .dark])
	func `titles are readable on the header colors, and letters on a friend's face`(style: UIUserInterfaceStyle) {
		for background in [UIColor.headerBlue, .headerYellow, .headerTeal, .white, .facePink, .faceLilac] {
			#expect(contrast(.onHeader, background, style) >= 4.5)
		}
	}

	/// Bold text of at least 14 points and icons need 3 to 1.
	@Test(arguments: [UIUserInterfaceStyle.light, .dark])
	func `large bold text and icons are readable on strong colors`(style: UIUserInterfaceStyle) {
		#expect(contrast(.onAction, .actionFill, style) >= 3)
		for tile in [UIColor.adviceIcon, .tileTeal, .tilePink, .tileOrange, .headerPurple, .actionFill] {
			#expect(contrast(.white, tile, style) >= 3)
		}
	}

	@Test func `button text is large and bold at the smallest text size`() {
		let smallest = UITraitCollection(preferredContentSizeCategory: .extraSmall)
		#expect(UIFont.preferredFont(forTextStyle: .title3, compatibleWith: smallest).pointSize >= 14)
	}

	private func contrast(_ a: UIColor, _ b: UIColor, _ style: UIUserInterfaceStyle) -> Double {
		let levels = [luminance(a, style), luminance(b, style)].sorted()
		return (levels[1] + 0.05) / (levels[0] + 0.05)
	}

	private func luminance(_ color: UIColor, _ style: UIUserInterfaceStyle) -> Double {
		var (red, green, blue) = (CGFloat.zero, CGFloat.zero, CGFloat.zero)
		color.resolvedColor(with: UITraitCollection(userInterfaceStyle: style)).getRed(&red, green: &green, blue: &blue, alpha: nil)
		let linear = [red, green, blue].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
		return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
	}
}
