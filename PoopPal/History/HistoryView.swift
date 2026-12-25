import SwiftUI

struct HistoryView: View {
	@Environment(EntryStore.self) private var store
	@Environment(\.timeZone) private var timeZone
	/// `nil` follows today, also after midnight.
	@State private var chosenDay: LocalDay?
	@State private var chosenMonth: HistoryMonth?
	@State private var request: LogRequest?
	@State private var entryToDelete: LogEntry?
	@State private var failure: FailedChange?

	var body: some View {
		TimelineView(.everyMinute) { _ in
			let calendar = HistoryCalendar(entries: store.entries, now: .now, timeZone: timeZone)
			let day = chosenDay ?? calendar.today
			ScrollView {
				VStack(alignment: .leading, spacing: 20) {
					MonthGrid(
						calendar: calendar,
						month: Binding(get: { chosenMonth ?? HistoryMonth(containing: day) }, set: { chosenMonth = $0 }),
						selected: Binding(get: { day }, set: { chosenDay = $0 == calendar.today ? nil : $0 })
					)
					MonthLegend()
					DayLogs(
						day: day,
						entries: calendar.entries(on: day),
						isToday: day == calendar.today,
						canAdd: calendar.canAdd(on: day),
						open: { request = $0 },
						delete: { entryToDelete = $0 }
					)
				}
				.padding(.horizontal, 22)
				.padding(.vertical, 12)
			}
		}
		.logCover($request)
		.alert(
			"Delete this log?",
			isPresented: Binding(get: { entryToDelete != nil }, set: { if !$0 { entryToDelete = nil } }),
			presenting: entryToDelete
		) { entry in
			Button("Delete", role: .destructive) { delete(entry) }
			Button("Cancel", role: .cancel) {}
		} message: { entry in
			Text("\(entry.occurredAt.relativeText)\n\(entry.summary)\n\nYou cannot undo this.")
		}
		.storageAlert($failure)
	}

	private func delete(_ entry: LogEntry) {
		do {
			try store.delete(id: entry.id)
		} catch {
			failure = .delete
		}
	}
}

private struct DayLogs: View {
	let day: LocalDay
	let entries: [LogEntry]
	let isToday: Bool
	let canAdd: Bool
	let open: (LogRequest) -> Void
	let delete: (LogEntry) -> Void

	var body: some View {
		VStack(alignment: .leading, spacing: 6) {
			Text(day.longText)
				.font(.screenTitle)
				.accessibilityAddTraits(.isHeader)
			if entries.isEmpty {
				Text("No logs on this day")
					.font(.supporting)
					.foregroundStyle(.mutedText)
			}
			ForEach(entries) { entry in
				HStack(spacing: 4) {
					Button { open(.edit(entry)) } label: { EntryRow(entry: entry, listedOn: day) }
						.buttonStyle(.pictureCard())
						.accessibilityHint("Edits this log")
					Button("Delete", systemImage: "trash") { delete(entry) }
						.labelStyle(.iconOnly)
						.foregroundStyle(.mutedText)
						.frame(width: 44, height: 44)
						.contentShape(.rect)
						.accessibilityLabel("Delete the log from \(entry.occurredAt.relativeText)")
				}
			}
			if canAdd {
				VStack(spacing: 4) {
					Button("Add a poop") { open(.poop(on: isToday ? nil : day)) }
						.buttonStyle(.main)
					Button("Log symptoms only") { open(.checkIn(on: isToday ? nil : day)) }
						.buttonStyle(.quiet)
					if !isToday {
						Text("The time starts at noon. You can change it after you save.")
							.font(.supporting)
							.foregroundStyle(.mutedText)
							.multilineTextAlignment(.center)
					}
				}
				.padding(.top, 14)
			}
		}
	}
}

#Preview {
	@Previewable @State var store = try! EntryStore.inMemory()
	HistoryView()
		.environment(store)
		.environment(LoggedEveryPoopAnswer())
}
