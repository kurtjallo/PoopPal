import Foundation
import Testing
@testable import PoopPal

@MainActor struct LogRequestTests {
	/// Home shows the old rows for a moment after an edit. A tap on one must not bring the old time back.
	@Test func `editing from an old row starts with the saved log`() throws {
		let store = try EntryStore.inMemory()
		let old = LogEntry(
			kind: .poop(Poop(shape: .smoothSnake, size: .medium, color: .brown)),
			occurredAt: Date(timeIntervalSince1970: 1_800_000_000),
			timeZone: .gmt
		)
		var moved = old
		moved.occurredAt -= 86_400
		try store.save(old)
		try store.save(moved)

		guard case .edit(let entry)? = LogRequest.edit(old).current(in: store.entries) else {
			Issue.record("The log did not open")
			return
		}
		#expect(entry == moved)
		#expect(entry != old)

		try store.delete(id: old.id)
		#expect(LogRequest.edit(old).current(in: store.entries) == nil)
	}

	@Test func `a new log needs no saved log`() {
		#expect(LogRequest.poop().current(in: [])?.id == "poop")
		#expect(LogRequest.checkIn().current(in: [])?.id == "checkIn")
	}
}
