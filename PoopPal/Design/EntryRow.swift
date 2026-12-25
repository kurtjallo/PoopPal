import SwiftUI

/// One log in a list: its picture, its time, and what you logged. Put it in a button that edits the log.
struct EntryRow: View {
	let entry: LogEntry
	/// The day this list is about. If travel moved the time to another day, the row shows that date too.
	var listedOn: LocalDay?
	var tile = Color.actionSoft

	@Environment(\.dynamicTypeSize) private var typeSize
	@Environment(\.timeZone) private var timeZone

	var body: some View {
		let layout = typeSize.isAccessibilitySize
			? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
			: AnyLayout(HStackLayout(spacing: 14))
		layout {
			EntryTile(entry: entry, color: tile)
			VStack(alignment: .leading, spacing: 2) {
				Text(entry.poop == nil ? "Check-in, \(time)" : time)
				Text(entry.summary)
					.font(.supporting)
					.foregroundStyle(.mutedText)
			}
			.multilineTextAlignment(.leading)
		}
		.padding(.horizontal, 14)
		.padding(.vertical, 12)
		.frame(maxWidth: .infinity, alignment: .leading)
	}

	private var time: String {
		let isMoved = listedOn.map { $0 != LocalDay(entry.occurredAt, in: timeZone) } ?? false
		return entry.occurredAt.formatted(
			Date.FormatStyle(date: isMoved ? .abbreviated : .omitted, time: .shortened, timeZone: timeZone)
		)
	}
}

struct EntryTile: View {
	let entry: LogEntry
	let color: Color

	var body: some View {
		Group {
			if let poop = entry.poop {
				StoolShapeArt(shape: poop.shape, size: poop.size, color: poop.color).frame(width: 50)
			} else {
				Image(systemName: "list.clipboard.fill")
					.font(.system(size: 26, weight: .bold))
					.foregroundStyle(.action)
			}
		}
		.frame(width: 58, height: 58)
		.background(color, in: .rect(cornerRadius: 18, style: .continuous))
		.accessibilityHidden(true)
	}
}
