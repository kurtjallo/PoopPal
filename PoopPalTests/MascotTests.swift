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

	@Test func `the character stays away when a log with a health answer does not save`() {
		#expect(poop(daysAgo: 0).allowsMascot)
		#expect(!poop(daysAgo: 0, [.fever]).allowsMascot)
		#expect(!poop(.smoothSnake, .black, daysAgo: 0).allowsMascot)
		#expect(!poop(.smoothSnake, .red, daysAgo: 0).answering(.food).allowsMascot)
		#expect(!LogEntry(kind: .checkIn, occurredAt: now, symptoms: [.fever]).allowsMascot)
	}

	@Test func `the picture shrinks and then goes away next to very large text`() {
		#expect(MascotView.maxHeight(at: .accessibility1) <= 110)
		#expect(MascotView.isShown(at: .accessibility2))
		#expect(!MascotView.isShown(at: .accessibility3))
		#expect(!MascotView.isShown(at: .accessibility5))
	}
}
