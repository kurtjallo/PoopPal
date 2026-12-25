import SwiftUI
import Testing
import UIKit
@testable import PoopPal

struct ContrastTests {
	@Test(arguments: [UIUserInterfaceStyle.light, .dark])
	func `text is readable on every background`(style: UIUserInterfaceStyle) {
		for background in [UIColor.screen, .softCard, .actionSoft] {
			#expect(contrast(.cocoa, background, style) >= 4.5)
			#expect(contrast(.action, background, style) >= 4.5)
		}
		#expect(contrast(.mutedText, .screen, style) >= 4.5)
		#expect(contrast(.mutedText, .softCard, style) >= 4.5)
		#expect(contrast(.onAction, .action, style) >= 4.5)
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
