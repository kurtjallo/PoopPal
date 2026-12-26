import Foundation
import Testing
@testable import PoopPal

struct LogFlowTests {
	private struct DiskFull: Error {}

	private let noon = Date(timeIntervalSince1970: 1_798_718_400) // 2026-12-31 12:00 UTC
	private let old = LogEntry(
		kind: .poop(Poop(shape: .mushy, size: .large, color: .black, colorCause: .medicine)),
		occurredAt: Date(timeIntervalSince1970: 1_798_675_200), // 2026-12-31 00:00 UTC
		timeZone: .gmt,
		symptoms: [.fever]
	)

	@Test func `three taps save one log at the current time`() throws {
		var saved: [LogEntry] = []
		var flow = LogFlow(.poop)
		flow.choose(.smoothSnake)
		#expect(flow.step == .size)
		flow.choose(.medium)
		#expect(flow.step == .color)
		#expect(saved.isEmpty)
		flow.choose(.brown, now: noon, timeZone: .gmt) { saved.append($0) }

		let entry = try #require(saved.first)
		#expect(saved.count == 1)
		#expect(entry.poop == Poop(shape: .smoothSnake, size: .medium, color: .brown))
		#expect(entry.occurredAt == noon)
		#expect(flow.step == .done(entry))
	}

	@Test func `changes after saving keep the same id`() throws {
		var saved: [LogEntry] = []
		var flow = LogFlow(.poop)
		flow.choose(.liquid)
		flow.choose(.small)
		flow.choose(.brown, now: noon) { saved.append($0) }
		var entry = try #require(flow.entry)
		entry.symptoms = [.fever]
		flow.store(entry) { saved.append($0) }
		flow.goBack()
		#expect(flow.step == .color)
		flow.choose(.green, now: noon.addingTimeInterval(60)) { saved.append($0) }

		#expect(saved.count == 3)
		#expect(Set(saved.map(\.id)).count == 1)
		#expect(saved.last?.symptoms == [.fever])
		#expect(saved.last?.poop?.color == .green)
		#expect(saved.last?.occurredAt == noon)
	}

	@Test func `a failed save keeps the answers and can be retried`() throws {
		var flow = LogFlow(.poop)
		flow.choose(.pebbles)
		flow.choose(.small)
		flow.choose(.brown, now: noon) { _ in throw DiskFull() }
		let entry = try #require(flow.entry)
		#expect(flow.step == .notSaved(entry))
		#expect(entry.poop == Poop(shape: .pebbles, size: .small, color: .brown))

		flow.store(entry) { _ in throw DiskFull() }
		#expect(flow.failedSaves == 2)

		var saved: [LogEntry] = []
		flow.store(entry) { saved.append($0) }
		#expect(saved == [entry])
		#expect(flow.step == .done(entry))
	}

	@Test func `the time can move to an earlier day but never to the future`() throws {
		let newYork = try #require(TimeZone(identifier: "America/New_York"))
		var saved: [LogEntry] = []
		var flow = LogFlow(.editing(old))
		flow.changeTime(to: noon.addingTimeInterval(-86_400), now: noon, timeZone: .gmt) { saved.append($0) }
		#expect(saved.last?.localDay.text == "2026-12-30")

		flow.changeTime(to: noon.addingTimeInterval(3600), now: noon, timeZone: .gmt) { saved.append($0) }
		#expect(saved.last?.occurredAt == noon)

		let justAfterMidnightUTC = noon.addingTimeInterval(-43_000)
		flow.changeTime(to: justAfterMidnightUTC, now: noon, timeZone: newYork) { saved.append($0) }
		#expect(saved.last?.localDay.text == "2026-12-30")
		#expect(Set(saved.map(\.id)) == [old.id])
	}

	@Test func `editing starts with the old answers and keeps what was not asked`() throws {
		let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
		var flow = LogFlow(.editing(old))
		#expect(flow.step == .shape)
		#expect((flow.shape, flow.size, flow.color) == (.mushy, .large, .black))

		var saved: [LogEntry] = []
		flow.choose(.liquid)
		flow.choose(.large)
		flow.choose(.black, now: noon, timeZone: tokyo) { saved.append($0) }
		var expected = old
		expected.kind = .poop(Poop(shape: .liquid, size: .large, color: .black, colorCause: .medicine))
		#expect(saved == [expected])
	}

	@Test func `the period switch saves at once, and new answers keep it`() throws {
		var flow = LogFlow(.poop)
		var saved: [LogEntry] = []
		flow.choose(.mushy)
		flow.choose(.small)
		flow.choose(.brown) { saved.append($0) }
		var entry = try #require(flow.entry)
		#expect(!entry.isOnPeriod)
		entry.isOnPeriod = true
		flow.store(entry) { saved.append($0) }
		#expect(saved.last?.isOnPeriod == true)
		#expect(saved.last?.summary == "Mushy, small, brown\nOn my period")
		flow.goBack()
		flow.choose(.green) { saved.append($0) }
		#expect(saved.last?.isOnPeriod == true)
		#expect(Set(saved.map(\.id)).count == 1)
	}

	@Test func `a new color drops the reason given for the old color`() {
		var flow = LogFlow(.editing(old))
		flow.choose(.mushy)
		flow.choose(.large)
		flow.choose(.red) { _ in }
		#expect(flow.entry?.poop?.color == .red)
		#expect(flow.entry?.poop?.colorCause == nil)
	}

	@Test func `a failed change of color does not lose the reason for the saved color`() {
		var flow = LogFlow(.editing(old))
		flow.choose(.mushy)
		flow.choose(.large)
		flow.choose(.red) { _ in throw DiskFull() }
		flow.goBack()
		flow.choose(.black) { _ in }
		#expect(flow.savedEntry?.poop?.colorCause == .medicine)
	}

	@Test func `the only symptom of a saved check-in can be removed`() {
		var saved: [LogEntry] = []
		var flow = LogFlow(.checkIn)
		#expect(flow.savedEntry == nil)
		flow.checkIn([.severePain], now: noon) { saved.append($0) }
		#expect(flow.savedEntry == saved.last)
		flow.goBack()
		flow.checkIn([], now: noon) { saved.append($0) }
		#expect(saved.last?.symptoms == [])
		#expect(Set(saved.map(\.id)).count == 1)
	}

	@Test func `a check-in saves symptoms without a poop`() throws {
		var saved: [LogEntry] = []
		var flow = LogFlow(.checkIn)
		#expect(flow.previousStep == nil)
		flow.checkIn([.vomiting, .severePain], now: noon) { saved.append($0) }
		let entry = try #require(saved.first)
		#expect(entry.kind == .checkIn)
		#expect(entry.symptoms == [.vomiting, .severePain])
		flow.goBack()
		#expect(flow.step == .checkIn)
		#expect(LogFlow(.editing(entry)).step == .checkIn)
	}

	@Test func `a log for a past day keeps that time, and never a future one`() throws {
		var saved: [LogEntry] = []
		let lastWeek = noon.addingTimeInterval(-7 * 86_400)
		var flow = LogFlow(.poop, at: lastWeek)
		flow.choose(.smoothSnake)
		flow.choose(.medium)
		flow.choose(.brown, now: noon, timeZone: .gmt) { saved.append($0) }
		#expect(saved.last?.occurredAt == lastWeek)
		#expect(saved.last?.localDay.text == "2026-12-24")

		var checkIn = LogFlow(.checkIn, at: noon.addingTimeInterval(60))
		checkIn.checkIn([.fever], now: noon, timeZone: .gmt) { saved.append($0) }
		#expect(saved.last?.occurredAt == noon)
	}
}
