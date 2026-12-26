import SwiftUI

struct HomeView: View {
	static let doctorReminder = "PoopPal is a tracker. It does not give medical advice. Talk to a doctor before you make a medical decision."

	@Environment(EntryStore.self) private var store
	@Environment(LoggedEveryPoopAnswer.self) private var loggedEveryPoop
	@Environment(\.ageGroup) private var ageGroup
	@Environment(\.timeZone) private var timeZone
	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@State private var request: LogRequest?
	/// What the page showed when the log screen opened. It stays until that screen is gone, so you see the change.
	@State private var coveredCard: TodayCard?
	@State private var failure: FailedChange?
	/// The health check that you last saw here. It stays while the log screen covers the page.
	@State private var seenHealth: HealthCheck?
	@AccessibilityFocusState private var titleFocused: Bool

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
			let current = TodayCard(entries: store.entries, now: now, timeZone: timeZone, notYetDay: store.notYetDay)
			let card = coveredCard ?? current
			page(card, health: health, today: today)
				.animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.3), value: card)
				// VoiceOver cannot move here while the log screen covers the page, so a change counts when that is gone.
				.onChange(of: coveredCard == nil ? health : seenHealth, initial: true) { _, new in
					if seenHealth != nil { titleFocused = true }
					seenHealth = new
				}
		}
		.logCover($request)
		.task(id: request == nil) {
			guard request == nil, coveredCard != nil else { return }
			if !reduceMotion { try? await Task.sleep(for: .seconds(0.35)) }
			if !Task.isCancelled { coveredCard = nil }
		}
		.storageAlert($failure)
	}

	@ViewBuilder private func page(_ card: TodayCard, health: HealthCheck, today: LocalDay) -> some View {
		let isCalm = ageGroup == .adult ? !health.allowsMascot : health.needsAnAdult
		let actions = CardActions(
			card: card,
			isCalm: isCalm,
			open: {
				guard let current = $0.current(in: store.entries) else { return }
				coveredCard = card
				request = current
			},
			notYet: { store.setNotYet(today) }
		)
		if !isCalm {
			HeaderPage(color: card.color, hasTiles: true) { space in
				MascotHeader(mood: card.mood, words: card.words + (card.fillsPage ? "" : "!"), height: card.fillsPage ? space.free : space.page * 0.52)
			} content: {
				actions.padding(.horizontal, 22).padding(.vertical, 18)
			}
		} else {
			HeaderPage(color: .calm) { _ in
				TabTitle(title: AppTab.home.title, color: .cocoa).accessibilityFocused($titleFocused)
			} content: {
				VStack(alignment: .leading, spacing: 28) {
					if ageGroup == .teen {
						TellAnAdultCard()
					} else {
						ForEach(health.advice) { AdviceCard(advice: $0) }
						if let question = health.questions.first {
							openQuestion(question, today: today)
						}
					}
					VStack(alignment: .leading, spacing: 14) {
						Text(card.words).font(.heading).accessibilityAddTraits(.isHeader)
						actions
					}
				}
				.padding(.horizontal, 22)
				.padding(.bottom, 18)
			}
			// Starts at the top again when a card or the question changes.
			.id(health)
		}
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

private extension TodayCard {
	var words: String {
		switch self {
		case .question: "Did you poop today?"
		case .notYet: "No rush!"
		case .poops(let poops): poops.count == 1 ? "1 time today" : "\(poops.count) times today"
		}
	}

	/// The bored capybara goes away after **Not yet**, because there it could feel like blame.
	var mood: MascotView.Mood {
		switch self {
		case .question: .waiting
		case .notYet: .hello
		case .poops: .laughing
		}
	}

	var color: HeaderColor {
		switch self {
		case .question, .notYet: .purple
		case .poops: .blue
		}
	}

	var fillsPage: Bool {
		if case .poops = self { false } else { true }
	}
}

/// What you can do on Home, and today's poops.
private struct CardActions: View {
	let card: TodayCard
	let isCalm: Bool
	let open: (LogRequest) -> Void
	let notYet: () -> Void

	var body: some View {
		VStack(spacing: 14) {
			switch card {
			case .question:
				Button("Yes, log it!") { open(.poop()) }.buttonStyle(.main)
				Button("Not yet", action: notYet).buttonStyle(.outline)
			case .notYet:
				Button("Log a poop") { open(.poop()) }.buttonStyle(.main)
			case .poops(let poops):
				ForEach(poops) { poop in
					Button { open(.edit(poop)) } label: { EntryRow(entry: poop, tile: isCalm ? .line : .actionSoft) }
						.buttonStyle(.card())
						.accessibilityHint("Edits this log")
				}
				Button("Log another") { open(.poop()) }.buttonStyle(.main)
			}
			Button("Log symptoms only") { open(.checkIn()) }
				.buttonStyle(.quiet)
				.padding(.vertical, -4)
			// Last, so the buttons are between it and the capybara.
			Text(HomeView.doctorReminder)
				.font(.supporting)
				.foregroundStyle(.mutedText)
				.multilineTextAlignment(.center)
				.frame(maxWidth: .infinity)
		}
	}
}

#Preview {
	@Previewable @State var store = try! EntryStore.inMemory()
	HomeView()
		.environment(store)
		.environment(LoggedEveryPoopAnswer())
}
