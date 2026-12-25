import SwiftUI

/// One log in a list: its picture, its time, and what you logged. Put it in a button that edits the log.
struct EntryRow: View {
	let entry: LogEntry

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
			}
			VStack(alignment: .leading, spacing: 2) {
				Text(entry.occurredAt, format: Date.FormatStyle(date: .omitted, time: .shortened, timeZone: timeZone))
				Text(entry.summary)
					.font(.supporting)
					.foregroundStyle(.mutedText)
			}
			.multilineTextAlignment(.leading)
		}
		.padding(.horizontal, 16)
		.padding(.vertical, 12)
		.frame(maxWidth: .infinity, alignment: .leading)
	}
}
