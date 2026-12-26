import Foundation
import SwiftData
import Testing
@testable import PoopPal

#if targetEnvironment(simulator)
nonisolated private let isSimulator = true
#else
nonisolated private let isSimulator = false
#endif

/// The log as the app stored it before "On my period". The database finds it by the name of the class.
private enum OldVersion {
	@Model final class StoredEntry {
		@Attribute(.unique) var id: UUID
		var occurredAt: Date
		var localDay: String
		var symptoms: [String]
		var shape: Int?
		var size: String?
		var color: String?
		var colorCause: String?

		init(id: UUID, occurredAt: Date) {
			self.id = id
			self.occurredAt = occurredAt
			localDay = "2027-01-01"
			symptoms = ["fever"]
			(shape, size, color) = (4, "medium", "red")
			colorCause = "food"
		}
	}
}

struct StorageTests {
	private let noon = Date(timeIntervalSince1970: 1_798_804_800.123)
	private let folder = URL.temporaryDirectory.appending(path: "StorageTests-\(UUID().uuidString)")

	private func poop(id: UUID = UUID(), at date: Date, color: StoolColor = .brown) -> LogEntry {
		LogEntry(id: id, kind: .poop(Poop(shape: .smoothSnake, size: .medium, color: color)), occurredAt: date)
	}

	/// Opens the folder in a new store, as an app restart does.
	private func withFolder(_ test: () throws -> Void) throws {
		defer { try? FileManager.default.removeItem(at: folder) }
		try test()
	}

	@Test func `poops and check-ins survive a restart`() throws {
		try withFolder {
			let farAway = try #require(TimeZone(identifier: "Pacific/Kiritimati"))
			let red = LogEntry(
				kind: .poop(Poop(shape: .liquid, size: .large, color: .red, colorCause: .food)),
				occurredAt: noon,
				timeZone: farAway,
				symptoms: [.straining, .visibleBlood]
			)
			let checkIn = LogEntry(kind: .checkIn, occurredAt: noon + 60, symptoms: Set(Symptom.allCases), isOnPeriod: true)
			let store = try EntryStore(folder: folder)
			#expect(store.entries.isEmpty)
			try store.save(red)
			try store.save(checkIn)

			#expect(try EntryStore(folder: folder).entries == [checkIn, red])
		}
	}

	@Test func `a log from before the period switch still opens`() throws {
		try withFolder {
			let id = UUID()
			try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
			try autoreleasepool {
				let old = try ModelContainer(
					for: OldVersion.StoredEntry.self,
					configurations: ModelConfiguration(url: folder.appending(path: "log.store"), cloudKitDatabase: .none)
				)
				let context = ModelContext(old)
				context.insert(OldVersion.StoredEntry(id: id, occurredAt: noon))
				try context.save()
			}
			let store = try EntryStore(folder: folder)
			var entry = try #require(store.entries.first)
			#expect(entry.id == id && entry.symptoms == [.fever] && entry.poop?.colorCause == .food)
			#expect(!entry.isOnPeriod)
			entry.isOnPeriod = true
			try store.save(entry)
			#expect(try EntryStore(folder: folder).entries == [entry])
		}
	}

	@Test func `saving the same ID replaces the entry`() throws {
		try withFolder {
			let first = poop(at: noon, color: .green)
			let edited = LogEntry(id: first.id, kind: .checkIn, occurredAt: noon - 60, symptoms: [.fever])
			let store = try EntryStore(folder: folder)
			try store.save(first)
			try store.save(edited)

			#expect(store.entries == [edited])
			#expect(try EntryStore(folder: folder).entries == [edited])
		}
	}

	@Test func `a deleted entry stays deleted`() throws {
		try withFolder {
			let (kept, removed) = (poop(at: noon), poop(at: noon + 1))
			let store = try EntryStore(folder: folder)
			try store.save(kept)
			try store.save(removed)
			try store.delete(id: removed.id)
			try store.delete(id: UUID())

			#expect(store.entries == [kept])
			#expect(try EntryStore(folder: folder).entries == [kept])
		}
	}

	@Test func `entries are newest first, whatever order you save them in`() throws {
		try withFolder {
			let store = try EntryStore(folder: folder)
			for offset in [0.0, 120, -60, 60, 60] { try store.save(poop(at: noon + offset)) }

			#expect(store.entries.map(\.occurredAt) == [120, 60, 60, 0, -60].map { noon + $0 })
			#expect(try EntryStore(folder: folder).entries == store.entries)
		}
	}

	@Test func `a log that belongs to one account cannot move to another`() throws {
		let store = try EntryStore.inMemory()
		let (owner, other) = (UUID(), UUID())
		try store.link(to: owner)
		#expect(throws: LogBelongsToAnotherAccount.self) { try store.link(to: other) }
		#expect(store.owner == owner)
	}

	@Test func `stores in memory do not share entries`() throws {
		let store = try EntryStore.inMemory()
		try store.save(poop(at: noon))
		#expect(store.entries.count == 1)
		#expect(try EntryStore.inMemory().entries.isEmpty)
	}

	@Test func `the folder stays out of backups, even if the flag was lost`() throws {
		try withFolder {
			// A new URL each time, because URL keeps old answers.
			func isExcluded() throws -> Bool? {
				try URL(filePath: folder.path).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
			}
			try EntryStore(folder: folder).save(poop(at: noon))
			#expect(try isExcluded() == true)
			#expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).contains("log.store"))

			var values = URLResourceValues()
			values.isExcludedFromBackup = false
			var url = folder
			try url.setResourceValues(values)
			#expect(try isExcluded() == false)

			_ = try EntryStore(folder: folder)
			#expect(try isExcluded() == true)
		}
	}

	@Test func `the "Not yet" day survives a restart, and stays in the folder that is not backed up`() throws {
		try withFolder {
			let settings = try oldSettings(nil)
			let day = LocalDay("2026-12-24")
			let store = try EntryStore(folder: folder, oldSettings: settings)
			#expect(store.notYetDay == nil)
			store.setNotYet(day)
			#expect(store.notYetDay == day)
			#expect(UserDefaults.standard.string(forKey: "notYetDay") == nil)

			let reopened = try EntryStore(folder: folder, oldSettings: settings)
			#expect(reopened.notYetDay == day)
			try reopened.eraseLog()
			#expect(reopened.notYetDay == nil)
			#expect(try EntryStore(folder: folder, oldSettings: settings).notYetDay == nil)
		}
	}

	@Test func `a "Not yet" day from an older version moves out of the settings that iCloud backs up`() throws {
		try withFolder {
			let settings = try oldSettings("2026-12-24")
			#expect(try EntryStore(folder: folder, oldSettings: settings).notYetDay == LocalDay("2026-12-24"))
			#expect(settings.object(forKey: "notYetDay") == nil)
			#expect(try EntryStore(folder: folder, oldSettings: settings).notYetDay == LocalDay("2026-12-24"))
		}
	}

	@Test func `a "Not yet" day that cannot be saved does not stop the app`() throws {
		try withFolder {
			let settings = try oldSettings("2026-12-24")
			// A folder in its place makes every write fail.
			let blocker = folder.appending(path: "not-yet.txt/x")
			try FileManager.default.createDirectory(at: blocker, withIntermediateDirectories: true)
			let store = try EntryStore(folder: folder, oldSettings: settings)
			#expect(store.notYetDay == LocalDay("2026-12-24"))
			#expect(settings.object(forKey: "notYetDay") == nil)
			try store.save(poop(at: noon))
			#expect(store.entries.count == 1)
		}
	}

	private func oldSettings(_ day: String?) throws -> UserDefaults {
		let name = "StorageTests-\(UUID().uuidString)"
		let settings = try #require(UserDefaults(suiteName: name))
		settings.set(day, forKey: "notYetDay")
		return settings
	}

	@Test(.enabled(if: !isSimulator, "The simulator does not keep file protection levels"))
	func `every file is locked with the phone`() throws {
		try withFolder {
			let store = try EntryStore(folder: folder)
			try store.save(poop(at: noon))
			let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
			#expect(files.count >= 3)
			for path in [folder.path] + files.map({ folder.appending(path: $0).path }) {
				let level = try FileManager.default.attributesOfItem(atPath: path)[.protectionKey] as? FileProtectionType
				#expect(level == .completeUnlessOpen, "\(path)")
			}
		}
	}

	@Test func `a damaged database is an error and is not replaced`() throws {
		try withFolder {
			let database = folder.appending(path: "log.store")
			let damaged = Data(repeating: 7, count: 8192)
			try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
			try damaged.write(to: database)

			#expect(throws: (any Error).self) { try EntryStore(folder: folder) }
			#expect(try Data(contentsOf: database) == damaged)
		}
	}

	@Test func `changes wait for upload across a restart`() throws {
		try withFolder {
			let (kept, removed) = (poop(at: noon), poop(at: noon + 1))
			let store = try EntryStore(folder: folder)
			try store.save(kept)
			try store.save(removed)
			try store.delete(id: removed.id)
			try store.delete(id: UUID())

			let reopened = try EntryStore(folder: folder)
			let changes = try reopened.pendingChanges()
			#expect(changes.count == 2)
			#expect(Set(changes.map(\.action)) == [.save(kept), .delete(removed.id)])

			for change in changes { try reopened.markUploaded(change) }
			#expect(try EntryStore(folder: folder).pendingChanges().isEmpty)
			#expect(reopened.entries == [kept])
		}
	}

	@Test func `an edit made during an upload still waits`() throws {
		let store = try EntryStore.inMemory()
		let entry = poop(at: noon)
		try store.save(entry)
		let uploading = try #require(try store.pendingChanges().first)
		let edited = poop(id: entry.id, at: noon, color: .green)
		try store.save(edited)
		try store.markUploaded(uploading)

		#expect(try store.pendingChanges().map(\.action) == [.save(edited)])
	}
}
