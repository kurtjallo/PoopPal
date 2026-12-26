import Foundation
import Observation
import SwiftData

/// Your log, kept on this phone.
@Observable final class EntryStore {
	/// Newest first.
	private(set) var entries: [LogEntry]
	/// Goes up with every change that needs an upload.
	private(set) var changeCount = 0
	/// The account that holds the backup of this log. It stays after sign-out,
	/// so that nobody else's account can receive this log. Nil if there has never been a backup.
	private(set) var owner: UUID?
	private let container: ModelContainer
	/// The day you last tapped **Not yet**. It is not a log, and it is never uploaded.
	private(set) var notYetDay: LocalDay?
	/// Nil in memory only.
	private var notYetFile: URL?

	convenience init(
		folder: URL = .applicationSupportDirectory.appending(path: "Log"), oldSettings: UserDefaults = .standard
	) throws {
		try StorageFolder.prepare(folder)
		let database = folder.appending(path: "log.store")
		try self.init(ModelConfiguration(url: database, cloudKitDatabase: .none))
		try StorageFolder.protectFiles(in: folder)
		loadNotYet(from: folder.appending(path: "not-yet.txt"), oldSettings)
	}

	static func inMemory() throws -> EntryStore {
		try EntryStore(ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
	}

	private init(_ configuration: ModelConfiguration) throws {
		container = try ModelContainer(
			for: StoredEntry.self, StoredPendingChange.self, StoredOwner.self,
			configurations: configuration
		)
		let context = ModelContext(container)
		owner = try context.fetch(FetchDescriptor<StoredOwner>()).first?.id
		entries = try context
			.fetch(FetchDescriptor<StoredEntry>())
			.map { try $0.entry() }
			.sorted(by: Self.newestFirst)
	}

	/// Adds the entry, or replaces the one with the same ID.
	func save(_ entry: LogEntry) throws {
		try commit { context in
			if let stored = try context.storedEntry(entry.id) {
				stored.update(from: entry)
			} else {
				context.insert(StoredEntry(entry))
			}
			try context.markPending(entry.id)
		}
		entries.removeAll { $0.id == entry.id }
		entries.append(entry)
		entries.sort(by: Self.newestFirst)
		changeCount += 1
	}

	func delete(id: LogEntry.ID) throws {
		try commit { context in
			guard let stored = try context.storedEntry(id) else { return }
			context.delete(stored)
			try context.markPending(id)
		}
		entries.removeAll { $0.id == id }
		changeCount += 1
	}

	/// Deletes the log and forgets its owner. No deletion is sent to the backup.
	func eraseLog() throws {
		try commit { context in
			try context.deleteAll(StoredEntry.self)
			try context.deleteAll(StoredPendingChange.self)
			try context.deleteAll(StoredOwner.self)
		}
		entries = []
		owner = nil
		setNotYet(nil)
	}

	/// A new context for each write, so a failed write leaves nothing behind for the next one to save.
	private func commit(_ change: (ModelContext) throws -> Void) throws {
		let context = ModelContext(container)
		context.autosaveEnabled = false
		try change(context)
		try context.save()
	}

	/// The ID breaks ties, so entries with the same time keep their order after a restart.
	private static func newestFirst(_ a: LogEntry, _ b: LogEntry) -> Bool {
		(a.occurredAt, a.id.uuidString) > (b.occurredAt, b.id.uuidString)
	}
}

extension EntryStore {
	/// The file is next to the log, because that folder stays out of iCloud backup.
	/// A failure only brings the question back after a restart, so it must not stop anything.
	func setNotYet(_ day: LocalDay?) {
		notYetDay = day
		guard let notYetFile else { return }
		if let day {
			try? Data(day.text.utf8).write(to: notYetFile, options: [.atomic, .completeFileProtectionUnlessOpen])
		} else {
			try? FileManager.default.removeItem(at: notYetFile)
		}
	}

	private func loadNotYet(from file: URL, _ oldSettings: UserDefaults) {
		notYetFile = file
		notYetDay = (try? String(contentsOf: file, encoding: .utf8)).flatMap(LocalDay.init)
		// Older versions kept the day in the settings, which iCloud backs up.
		if let old = oldSettings.string(forKey: "notYetDay") {
			setNotYet(LocalDay(old))
			oldSettings.removeObject(forKey: "notYetDay")
		}
	}
}

/// A save or delete that has not been uploaded yet.
nonisolated struct PendingChange: Hashable, Sendable {
	enum Action: Hashable, Sendable {
		case save(LogEntry)
		case delete(LogEntry.ID)
	}

	let action: Action
	fileprivate let token: UUID
}

extension EntryStore {
	/// At most one change per entry, in no particular order.
	func pendingChanges() throws -> [PendingChange] {
		let saved = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
		return try ModelContext(container).fetch(FetchDescriptor<StoredPendingChange>()).map { change in
			PendingChange(
				action: saved[change.entryID].map { .save($0) } ?? .delete(change.entryID),
				token: change.token
			)
		}
	}

	/// Does nothing if the entry changed again after `change` was read, so the newer change still uploads.
	func markUploaded(_ change: PendingChange) throws {
		let token = change.token
		try commit { context in
			try context.delete(model: StoredPendingChange.self, where: #Predicate { $0.token == token })
		}
	}
}

extension EntryStore {
	/// Makes `newOwner` the only account that this log can be uploaded to, and marks the whole log for upload.
	/// Refuses if the log belongs to someone else. `eraseLog()` must come first.
	func link(to newOwner: UUID) throws {
		if owner == newOwner { return }
		guard owner == nil else { throw LogBelongsToAnotherAccount() }
		try commit { context in
			// Deletions from before the link are about entries that this account never had.
			try context.deleteAll(StoredPendingChange.self)
			for entry in entries { context.insert(StoredPendingChange(entryID: entry.id)) }
			context.insert(StoredOwner(id: newOwner))
		}
		owner = newOwner
	}

	/// For an account that no longer exists. The log stays and can be linked to a new account.
	func unlink() throws {
		try commit { try $0.deleteAll(StoredOwner.self) }
		owner = nil
	}

	/// Takes over what the backup holds, without marking anything for upload.
	/// A change on this phone that is still waiting for upload wins over the downloaded entry.
	/// An entry that was deleted on another phone goes away, even if it was edited here.
	func importBackup(_ downloaded: [LogEntry], deleted: Set<LogEntry.ID>) throws {
		var merged = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
		try commit { context in
			let waiting = Set(try context.fetch(FetchDescriptor<StoredPendingChange>()).map(\.entryID))
			var stored: [UUID: StoredEntry] = [:]
			for entry in try context.fetch(FetchDescriptor<StoredEntry>()) { stored[entry.id] = entry }

			for entry in downloaded where !waiting.contains(entry.id) && merged[entry.id] != entry {
				if let old = stored[entry.id] {
					old.update(from: entry)
				} else {
					let new = StoredEntry(entry)
					context.insert(new)
					stored[entry.id] = new
				}
				merged[entry.id] = entry
			}
			for id in deleted {
				if let old = stored[id] { context.delete(old) }
				merged[id] = nil
				if waiting.contains(id) {
					let changes = FetchDescriptor<StoredPendingChange>(predicate: #Predicate { $0.entryID == id })
					for change in try context.fetch(changes) { context.delete(change) }
				}
			}
		}
		let result = merged.values.sorted(by: Self.newestFirst)
		if result != entries { entries = result }
	}
}

private extension ModelContext {
	/// Deletes inside the context, so it saves or fails together with the rest of the change.
	func deleteAll<Model: PersistentModel>(_ model: Model.Type) throws {
		for item in try fetch(FetchDescriptor<Model>()) { delete(item) }
	}

	func storedEntry(_ id: UUID) throws -> StoredEntry? {
		try fetch(FetchDescriptor<StoredEntry>(predicate: #Predicate { $0.id == id })).first
	}

	func markPending(_ entryID: UUID) throws {
		let descriptor = FetchDescriptor<StoredPendingChange>(predicate: #Predicate { $0.entryID == entryID })
		if let change = try fetch(descriptor).first {
			change.token = UUID()
		} else {
			insert(StoredPendingChange(entryID: entryID))
		}
	}
}

/// Holds raw values, because SwiftData crashes on an enum value it does not know.
@Model private final class StoredEntry {
	@Attribute(.unique) var id: UUID
	var occurredAt: Date
	var localDay: String
	var symptoms: [String]
	/// The default lets a log from an older version open.
	var isOnPeriod: Bool = false
	/// The next four are empty for a check-in.
	var shape: Int?
	var size: String?
	var color: String?
	var colorCause: String?

	init(_ entry: LogEntry) {
		id = entry.id
		occurredAt = entry.occurredAt
		localDay = entry.localDay.text
		symptoms = []
		update(from: entry)
	}

	func update(from entry: LogEntry) {
		occurredAt = entry.occurredAt
		localDay = entry.localDay.text
		symptoms = entry.symptoms.map(\.rawValue).sorted()
		isOnPeriod = entry.isOnPeriod
		shape = entry.poop?.shape.rawValue
		size = entry.poop?.size.rawValue
		color = entry.poop?.color.rawValue
		colorCause = entry.poop?.colorCause?.rawValue
	}

	func entry() throws -> LogEntry {
		var entry = LogEntry(
			id: id,
			kind: try kind(),
			occurredAt: occurredAt,
			symptoms: Set(try symptoms.map { try known(Symptom(rawValue: $0)) }),
			isOnPeriod: isOnPeriod
		)
		entry.localDay = try known(LocalDay(localDay))
		return entry
	}

	private func kind() throws -> LogEntry.Kind {
		if shape == nil, size == nil, color == nil, colorCause == nil { return .checkIn }
		return .poop(Poop(
			shape: try known(shape.flatMap(StoolShape.init)),
			size: try known(size.flatMap(StoolSize.init)),
			color: try known(color.flatMap(StoolColor.init)),
			colorCause: try colorCause.map { try known(ColorCause(rawValue: $0)) }
		))
	}

	private func known<Value>(_ value: Value?) throws -> Value {
		guard let value else { throw UnreadableEntry() }
		return value
	}
}

/// Says that an entry was saved or deleted since the last upload.
/// If the entry still exists, the change is a save. If not, it is a delete.
@Model private final class StoredPendingChange {
	@Attribute(.unique) var entryID: UUID
	/// New on every change, so an upload cannot clear a change made after it started.
	var token: UUID

	init(entryID: UUID) {
		self.entryID = entryID
		token = UUID()
	}
}

@Model private final class StoredOwner {
	@Attribute(.unique) var id: UUID

	init(id: UUID) {
		self.id = id
	}
}

struct LogBelongsToAnotherAccount: Error {}

struct UnreadableEntry: Error {}
