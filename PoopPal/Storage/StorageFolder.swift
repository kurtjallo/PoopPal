import Foundation

/// The folder that holds the database and the extra files SQLite makes next to it.
enum StorageFolder {
	/// Files are locked with the phone, but a file that is already open stays usable.
	/// `.complete` would cut off a save that is running when the phone locks.
	private static let protection: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.completeUnlessOpen]

	/// Runs on every launch, because the backup flag can be lost.
	static func prepare(_ folder: URL) throws {
		let files = FileManager.default
		try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: protection)
		try files.setAttributes(protection, ofItemAtPath: folder.path)

		var folder = folder
		var values = URLResourceValues()
		values.isExcludedFromBackup = true
		try folder.setResourceValues(values)
	}

	/// Core Data gives its files a weaker level than the folder has, so set them again after it opens.
	static func protectFiles(in folder: URL) throws {
		let files = FileManager.default
		for file in try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
			try files.setAttributes(protection, ofItemAtPath: file.path)
		}
	}
}
