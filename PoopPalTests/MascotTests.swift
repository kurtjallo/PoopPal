import Foundation
import SwiftUI
import Testing
@testable import PoopPal

struct MascotTests {
	private let now = Date(timeIntervalSince1970: 1_798_286_400) // 2026-12-26 12:00 UTC

	private func allowsMascot(_ entries: [LogEntry]) -> Bool {
		checkHealth(entries, now: now, timeZone: .gmt).allowsMascot
	}

	private func poop(_ shape: StoolShape = .smoothSnake, _ color: StoolColor = .brown, daysAgo: Double, _ symptoms: Set<Symptom> = []) -> LogEntry {
		LogEntry(
			kind: .poop(Poop(shape: shape, size: .medium, color: color)),
			occurredAt: now - daysAgo * 24 * 3600,
			timeZone: .gmt,
			symptoms: symptoms
		)
	}

	@Test func `the character shows when there is nothing to ask or advise`() {
		#expect(allowsMascot([]))
		#expect(allowsMascot([poop(daysAgo: 1)]))
	}

	@Test func `the character never shows next to a health question`() {
		#expect(!allowsMascot([poop(.smoothSnake, .red, daysAgo: 1)]))
	}

	@Test func `the character never shows next to a warning or a tip`() {
		#expect(!allowsMascot([poop(daysAgo: 1, [.visibleBlood])]))
		#expect(!allowsMascot([poop(.pebbles, daysAgo: 1), poop(.pebbles, daysAgo: 2)]))
	}

	@Test(arguments: MascotView.Pose.allCases)
	func `the picture is small at the largest text sizes`(pose: MascotView.Pose) {
		for size in DynamicTypeSize.allCases where size.isAccessibilitySize {
			#expect(pose.width(at: size) <= 100)
		}
	}
}
