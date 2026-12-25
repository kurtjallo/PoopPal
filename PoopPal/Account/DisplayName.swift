import Foundation

/// The same rules for length and characters as the `profiles` table.
/// Only the server knows which words are not allowed, so it can still refuse a clean name.
nonisolated enum DisplayName {
	static let maxLength = 30
	static let notAllowed = "This name is not allowed, because it has a word that can offend people. Choose another name."

	/// Nil if nothing usable is left. A name must not turn the words around it backwards, and must have something to see.
	static func clean(_ text: String) -> String? {
		let allowed = text.unicodeScalars.filter {
			let kind = $0.properties.generalCategory
			return ![.control, .lineSeparator, .paragraphSeparator].contains(kind) && !$0.properties.isBidiControl
		}
		let trimmed = String(String.UnicodeScalarView(allowed)).trimmingCharacters(in: .whitespacesAndNewlines)
		let isVisible = trimmed.unicodeScalars.contains {
			!$0.properties.isDefaultIgnorableCodePoint && !$0.properties.isWhitespace && $0 != "\u{2800}" // an empty Braille letter
		}
		// Postgres counts code points. One emoji can be several.
		return isVisible && trimmed.unicodeScalars.count <= maxLength ? trimmed : nil
	}
}
