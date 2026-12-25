import Foundation
import Observation
import SwiftData

/// Your log, kept on this phone.
@Observable final class EntryStore {
	/// Newest first.
	private(set) var entries: [LogEntry]
	private let container: ModelContainer

	convenience init(folder: URL = .applicationSupportDirectory.appending(path: "Log")) throws {
		try StorageFolder.prepare(folder)
		let database = folder.appending(path: "log.store")
		try self.init(ModelConfiguration(url: database, cloudKitDatabase: .none))
		try StorageFolder.protectFiles(in: folder)
	}

	static func inMemory() throws -> EntryStore {
		try EntryStore(ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
	}

	private init(_ configuration: ModelConfiguration) throws {
		container = try ModelContainer(
			for: StoredEntry.self, StoredPendingChange.self,
			configurations: configuration
		)
		entries = try ModelContext(container)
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
	}

	func delete(id: LogEntry.ID) throws {
		try commit { context in
			guard let stored = try context.storedEntry(id) else { return }
			context.delete(stored)
			try context.markPending(id)
		}
		entries.removeAll { $0.id == id }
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

private extension ModelContext {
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
			symptoms: Set(try symptoms.map { try known(Symptom(rawValue: $0)) })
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
		guard let value else { throw UnreadableEntry(id: id) }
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

struct UnreadableEntry: Error {
	let id: UUID
}
