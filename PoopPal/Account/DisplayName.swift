import Foundation

/// The same rules for length and characters as the `profiles` table.
/// Only the server knows which words are not allowed, so it can still refuse a clean name.
nonisolated enum DisplayName {
	static let maxLength = 30
	static let notAllowed = "This name is not allowed, because it has a word that can offend people. Choose another name."

	/// Nil if nothing usable is left.
	static func clean(_ text: String) -> String? {
		let visible = text.unicodeScalars.filter { $0.properties.generalCategory != .control }
		let trimmed = String(String.UnicodeScalarView(visible)).trimmingCharacters(in: .whitespacesAndNewlines)
		// Postgres counts code points. One emoji can be several.
		return (1...maxLength).contains(trimmed.unicodeScalars.count) ? trimmed : nil
	}
}
