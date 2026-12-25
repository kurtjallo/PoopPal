import Foundation

/// The names of people you blocked, because the server returns only their IDs.
/// The file holds one account at a time and stays out of iCloud backup.
struct BlockedNames {
	private nonisolated struct Saved: Codable {
		let owner: UUID
		var names: [UUID: String]
	}

	var folder = URL.applicationSupportDirectory.appending(path: "Blocked")
	private var file: URL { folder.appending(path: "names.json") }

	func names(for owner: UUID) -> [UUID: String] {
		guard
			let data = try? Data(contentsOf: file),
			let saved = try? JSONDecoder().decode(Saved.self, from: data),
			saved.owner == owner
		else { return [:] }
		return saved.names
	}

	/// A failure costs only a name in a list, so it must not stop a block.
	func save(_ names: [UUID: String], for owner: UUID) {
		if names.isEmpty { return erase() }
		do {
			try StorageFolder.prepare(folder)
			try JSONEncoder().encode(Saved(owner: owner, names: names)).write(to: file, options: .atomic)
			try StorageFolder.protectFiles(in: folder)
		} catch {}
	}

	/// Removes the names of everyone except `owner`.
	func keepOnly(_ owner: UUID?) {
		if owner == nil || names(for: owner!).isEmpty { erase() }
	}

	private func erase() {
		try? FileManager.default.removeItem(at: file)
	}
}
