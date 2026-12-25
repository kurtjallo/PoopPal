import CoreTransferable
import Foundation

/// The whole log as a spreadsheet file (CSV), newest first.
/// Every cell comes from a fixed list or is a date, so no cell can hold a formula. Quote any free text that is added later.
nonisolated struct LogExport: Transferable {
	let entries: [LogEntry]
	var timeZone = TimeZone.current

	static var transferRepresentation: some TransferRepresentation {
		DataRepresentation(exportedContentType: .commaSeparatedText) { Data($0.csv.utf8) }
			.suggestedFileName { "PoopPal log \(LocalDay(.now, in: $0.timeZone).text).csv" }
	}

	var csv: String {
		let header = [
			"Day", "Time (\(timeZone.identifier))", "Time (UTC)", "Kind",
			"Shape type (1-7)", "Shape", "Size", "Color", "Color cause", "Symptoms",
		]
		return ([header] + entries.map(row)).map { $0.joined(separator: ",") + "\r\n" }.joined()
	}

	private func row(_ entry: LogEntry) -> [String] {
		let poop = entry.poop
		return [
			entry.localDay.text,
			time(entry.occurredAt, in: timeZone),
			time(entry.occurredAt, in: .gmt),
			poop == nil ? "check-in" : "poop",
			poop.map { String($0.shape.rawValue) } ?? "",
			poop?.shape.exportName ?? "",
			poop?.size.rawValue ?? "",
			poop?.color.rawValue ?? "",
			poop?.colorCause?.rawValue ?? "",
			entry.symptoms.map { $0.rawValue.replacing("_", with: " ") }.sorted().joined(separator: "; "),
		]
	}

	private func time(_ date: Date, in timeZone: TimeZone) -> String {
		let style = Date.ISO8601FormatStyle(dateTimeSeparator: .space, timeZone: timeZone)
		return date.formatted(style.year().month().day().time(includingFractionalSeconds: false))
	}
}

private nonisolated extension StoolShape {
	var exportName: String {
		switch self {
		case .pebbles: "pebbles"
		case .lumpyLog: "lumpy log"
		case .crackedLog: "cracked log"
		case .smoothSnake: "smooth snake"
		case .softBlobs: "soft blobs"
		case .mushy: "mushy"
		case .liquid: "liquid"
		}
	}
}
