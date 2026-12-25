import Foundation

/// The same rules as the `profiles` table, so the server does not refuse a name that the app accepted.
nonisolated enum DisplayName {
	static let maxLength = 30

	/// Nil if nothing usable is left.
	static func clean(_ text: String) -> String? {
		let visible = text.unicodeScalars.filter { $0.properties.generalCategory != .control }
		let trimmed = String(String.UnicodeScalarView(visible)).trimmingCharacters(in: .whitespacesAndNewlines)
		// Postgres counts code points. One emoji can be several.
		return (1...maxLength).contains(trimmed.unicodeScalars.count) ? trimmed : nil
	}
}
