import SwiftUI
import Testing
import UIKit
@testable import PoopPal

@MainActor struct ContrastTests {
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

	@Test(arguments: [UIUserInterfaceStyle.light, .dark])
	func `the numbers next to the chart are readable`(style: UIUserInterfaceStyle) throws {
		let entries = [LogEntry(kind: .poop(Poop(shape: .smoothSnake, size: .medium, color: .brown)), occurredAt: .now)]
		let summary = PatternsSummary(entries: entries, now: .now, timeZone: .current)
		let chart = FrequencyChart(periods: summary.days, title: "", lastDay: "")
			.frame(width: 300)
			.background(.card)
			.environment(\.colorScheme, style == .dark ? .dark : .light)
		let renderer = ImageRenderer(content: chart)
		renderer.scale = 3
		let image = try #require(renderer.cgImage)
		// Only the numbers are at the right edge.
		let numbers = try #require(image.cropping(to: CGRect(x: image.width - 24, y: 0, width: 24, height: image.height)))
		var pixels = [UInt8](repeating: 0, count: numbers.width * numbers.height * 4)
		let context = try #require(CGContext(
			data: &pixels, width: numbers.width, height: numbers.height, bitsPerComponent: 8, bytesPerRow: numbers.width * 4,
			space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
		))
		context.draw(numbers, in: CGRect(x: 0, y: 0, width: numbers.width, height: numbers.height))
		let strongest = stride(from: 0, to: pixels.count, by: 4).map { index in
			let color = UIColor(
				red: Double(pixels[index]) / 255, green: Double(pixels[index + 1]) / 255, blue: Double(pixels[index + 2]) / 255, alpha: 1
			)
			return contrast(color, .card, style)
		}.max()
		#expect(try #require(strongest) >= 4.5)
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
