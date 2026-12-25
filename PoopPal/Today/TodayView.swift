import SwiftUI

struct TodayView: View {
	@Environment(EntryStore.self) private var store
	@Environment(Friends.self) private var friends: Friends?
	@Environment(LoggedEveryPoopAnswer.self) private var loggedEveryPoop
	@Environment(\.timeZone) private var timeZone
	/// The day you last tapped **Not yet**, such as `2026-12-24`. It is not a log.
	@AppStorage("notYetDay") private var notYetDay = ""
	@State private var request: LogRequest?
	@State private var failure: FailedChange?

	var body: some View {
		// Ticks at midnight too, so a new day starts while the screen is open.
		TimelineView(.everyMinute) { _ in
			let now = Date.now
			let today = LocalDay(now, in: timeZone)
			let health = checkHealth(
				store.entries,
				now: now,
				timeZone: timeZone,
				loggedEveryPoop: loggedEveryPoop.value(on: today)
			)
			ScrollView {
				VStack(spacing: 32) {
					ForEach(health.advice) { AdviceCard(advice: $0) }
					if let question = health.questions.first {
						openQuestion(question, today: today)
					}
					OwnCard(
						card: TodayCard(entries: store.entries, now: now, timeZone: timeZone, notYetDay: LocalDay(notYetDay)),
						showsMascot: health.questions.isEmpty && !health.advice.contains { $0.urgency >= .soon },
						open: { request = $0 },
						notYet: { notYetDay = today.text }
					)
					FriendsSection()
				}
				.padding(.horizontal, 22)
				.padding(.vertical, 12)
			}
			.refreshable { await friends?.refresh() }
		}
		.logCover($request)
		.storageAlert($failure)
	}

	/// One at a time, in order. The next one appears after an answer.
	@ViewBuilder private func openQuestion(_ question: HealthQuestion, today: LocalDay) -> some View {
		switch question {
		case .color(let colorQuestion, let entryID):
			if let entry = store.entries.first(where: { $0.id == entryID }) {
				ColorQuestionView(question: colorQuestion, occurredAt: entry.occurredAt) { answer in
					do {
						try store.save(entry.answering(answer))
					} catch {
						failure = .save
					}
				}
			}
		case .loggedEveryPoop:
			LoggedEveryPoopView { loggedEveryPoop.set($0, on: today) }
		}
	}
}

private struct OwnCard: View {
	let card: TodayCard
	let showsMascot: Bool
	let open: (LogRequest) -> Void
	let notYet: () -> Void

	var body: some View {
		VStack(spacing: 4) {
			switch card {
			case .question:
				intro("Did you poop today?")
				Button("Yes, log it") { open(.poop()) }
					.buttonStyle(.main)
				Button("Not yet", action: notYet)
					.buttonStyle(.quiet)
			case .notYet:
				intro("No poop logged today", detail: "You can log at any time.")
				Button("Log a poop") { open(.poop()) }
					.buttonStyle(.main)
			case .poops(let poops):
				PoopCount(count: poops.count)
				VStack(spacing: 6) {
					ForEach(poops) { poop in
						Button { open(.edit(poop)) } label: { EntryRow(entry: poop) }
							.buttonStyle(.pictureCard())
							.accessibilityHint("Edits this log")
					}
				}
				.padding(.vertical, 16)
				Button("Add another") { open(.poop()) }
					.buttonStyle(.main)
			}
			Button("Log symptoms only") { open(.checkIn()) }
				.buttonStyle(.quiet)
		}
	}

	private func intro(_ title: String, detail: String? = nil) -> some View {
		VStack(spacing: 6) {
			if showsMascot {
				MascotView(mood: .hello)
					.frame(width: 190)
					.padding(.bottom, 14)
			}
			Text(title)
				.font(.screenTitle)
				.accessibilityAddTraits(.isHeader)
			if let detail {
				Text(detail)
					.font(.supporting)
					.foregroundStyle(.mutedText)
			}
		}
		.multilineTextAlignment(.center)
		.padding(.bottom, 18)
	}
}

private struct PoopCount: View {
	let count: Int

	var body: some View {
		HStack(spacing: 16) {
			Text(count, format: .number)
				.font(.system(size: 76, weight: .heavy, design: .rounded))
				.foregroundStyle(.action)
			Text(count == 1 ? "time today" : "times today")
				.font(.screenTitle)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
		.accessibilityElement(children: .combine)
		.accessibilityAddTraits(.isHeader)
	}
}

#Preview {
	@Previewable @State var store = try! EntryStore.inMemory()
	TodayView()
		.environment(store)
		.environment(LoggedEveryPoopAnswer())
}
