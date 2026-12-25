import Foundation

/// Moves changes between this phone and the backup of one account.
/// The app can close at any point. Whatever was not confirmed waits on the phone and is sent again.
struct LogSync {
	let owner: UUID
	let store: EntryStore
	let server: any AccountServer

	/// Returns how many changes the server refused. They keep waiting, and they do not stop the others.
	func upload() async throws -> Int {
		var refused: Set<PendingChange> = []
		while true {
			// Read again after each round, because you can log or edit while an upload runs.
			let waiting = try store.pendingChanges().filter { !refused.contains($0) }
			if waiting.isEmpty { return refused.count }
			for change in waiting {
				try Task.checkCancellation()
				do {
					try await send(change)
				} catch ServerError.refused {
					refused.insert(change)
				}
			}
		}
	}

	private func send(_ change: PendingChange) async throws {
		switch change.action {
		case .save(let entry):
			try await server.upload(entry, owner: owner)
			try store.markUploaded(change)
			// The server tells friends about poops from the last hour only.
			if entry.poop != nil, entry.occurredAt > .now - 3600 { await server.notifyFriends() }
		case .delete(let id):
			try await server.deleteEntry(id, owner: owner)
			try store.markUploaded(change)
		}
	}

	/// Returns false if the backup has logs that this version of the app cannot read.
	func download() async throws -> Bool {
		var entries: [LogEntry] = []
		var unreadable: Set<LogEntry.ID> = []
		var last: UUID?
		while case let page = try await server.entries(of: owner, after: last), !page.isEmpty {
			entries += page.compactMap(\.entry)
			unreadable.formUnion(page.filter { $0.entry == nil }.map(\.id))
			last = page.last?.id
		}
		// Read after the entries, so an entry that another phone deletes in between still goes away.
		var deleted: Set<LogEntry.ID> = []
		last = nil
		while case let page = try await server.deletedEntries(of: owner, after: last), !page.isEmpty {
			deleted.formUnion(page)
			last = page.last
		}
		try Task.checkCancellation()
		try store.importBackup(entries, deleted: deleted)
		return unreadable.isSubset(of: deleted)
	}
}
