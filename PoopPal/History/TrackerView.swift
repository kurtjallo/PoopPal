import SwiftUI

struct TrackerView: View {
	fileprivate enum Page { case patterns }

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
			let day = calendar.shownDay(chosenDay)
			HeaderPage(color: .yellow) { _ in
				TabTitle(title: AppTab.tracker.title)
			} content: {
				VStack(alignment: .leading, spacing: 20) {
					MonthGrid(
						calendar: calendar,
						month: Binding(get: { calendar.shownMonth(chosenMonth, for: day) }, set: { chosenMonth = $0 }),
						selected: Binding(get: { day }, set: { chosenDay = $0 == calendar.today ? nil : $0 })
					)
					RhythmCard(summary: PatternsSummary(entries: store.entries, now: .now, timeZone: timeZone))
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
				.padding(.vertical, 14)
			}
		}
		.navigationDestination(for: Page.self) { _ in PatternsView() }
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

/// The usual rhythm in one line. The charts are behind it.
private struct RhythmCard: View {
	let summary: PatternsSummary

	var body: some View {
		let words = summary.headlineParts
		NavigationLink(value: TrackerView.Page.patterns) {
			HStack(spacing: 14) {
				VStack(alignment: .leading, spacing: 0) {
					Text(words.lead)
					Text(words.main).font(.screenTitle)
				}
				.multilineTextAlignment(.leading)
				.frame(maxWidth: .infinity, alignment: .leading)
				Chevron()
			}
			.padding(.horizontal, 18)
			.padding(.vertical, 10)
		}
		.buttonStyle(.card(.sun))
		.accessibilityLabel(summary.headline)
		.accessibilityHint("Shows your patterns")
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
		VStack(alignment: .leading, spacing: 14) {
			Text(isToday ? "Today" : day.longText)
				.font(.heading)
				.accessibilityAddTraits(.isHeader)
			if entries.isEmpty {
				Text("No logs on this day")
					.font(.reading)
					.foregroundStyle(.mutedText)
			}
			ForEach(entries) { entry in
				Button { open(.edit(entry)) } label: {
					EntryRow(entry: entry, listedOn: day).padding(.trailing, 44)
				}
				.buttonStyle(.card())
				.accessibilityHint("Edits this log")
				// VoiceOver would read the trash button first, before the log it belongs to.
				.accessibilitySortPriority(1)
				.overlay(alignment: .trailing) {
					Button("Delete", systemImage: "trash.fill") { delete(entry) }
						.labelStyle(.tapTargetIcon)
						.font(.system(size: 17, weight: .bold))
						.foregroundStyle(.mutedText)
						.accessibilityLabel("Delete the log from \(entry.occurredAt.relativeText)")
						.padding(.trailing, 8)
				}
				.accessibilityElement(children: .contain)
			}
			if canAdd {
				Button("Add a poop") { open(.poop(on: isToday ? nil : day)) }
					.buttonStyle(.main)
				Button("Log symptoms only") { open(.checkIn(on: isToday ? nil : day)) }
					.buttonStyle(.quiet)
					.padding(.vertical, -4)
				if !isToday {
					Text("The time starts at noon. You can change it after you save.")
						.font(.supporting)
						.foregroundStyle(.mutedText)
						.multilineTextAlignment(.center)
						.frame(maxWidth: .infinity)
				}
			}
		}
	}
}

#Preview {
	@Previewable @State var store = try! EntryStore.inMemory()
	TrackerView()
		.environment(store)
		.environment(LoggedEveryPoopAnswer())
}
