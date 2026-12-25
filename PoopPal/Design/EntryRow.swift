import SwiftUI

/// One log in a list: its picture, its time, and what you logged. Put it in a button that edits the log.
struct EntryRow: View {
	let entry: LogEntry
	/// The day this list is about. If travel moved the time to another day, the row shows that date too.
	var listedOn: LocalDay?

	@Environment(\.dynamicTypeSize) private var typeSize
	@Environment(\.timeZone) private var timeZone

	var body: some View {
		let layout = typeSize.isAccessibilitySize
			? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
			: AnyLayout(HStackLayout(spacing: 16))
		layout {
			if let poop = entry.poop {
				StoolShapeArt(shape: poop.shape, size: poop.size, color: poop.color)
					.frame(width: 70, height: 40)
			} else {
				Image(systemName: "list.clipboard")
					.font(.title2)
					.foregroundStyle(.action)
					.frame(width: 70, height: 40)
					.accessibilityHidden(true)
			}
			VStack(alignment: .leading, spacing: 2) {
				Text(entry.poop == nil ? "Check-in, \(time)" : time)
				Text(entry.summary)
					.font(.supporting)
					.foregroundStyle(.mutedText)
			}
			.multilineTextAlignment(.leading)
		}
		.padding(.horizontal, 16)
		.padding(.vertical, 12)
		.frame(maxWidth: .infinity, alignment: .leading)
		.overlay {
			if entry.poop == nil {
				RoundedRectangle(cornerRadius: 20).strokeBorder(.action, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
			}
		}
	}

	private var time: String {
		let isMoved = listedOn.map { $0 != LocalDay(entry.occurredAt, in: timeZone) } ?? false
		return entry.occurredAt.formatted(
			Date.FormatStyle(date: isMoved ? .abbreviated : .omitted, time: .shortened, timeZone: timeZone)
		)
	}
}
