import SwiftUI

/// A log screen that a tab opens.
enum LogRequest: Identifiable {
	/// A past day starts at noon there. Without a day, the time is now.
	case poop(on: LocalDay? = nil)
	case checkIn(on: LocalDay? = nil)
	case edit(LogEntry)

	var id: String {
		switch self {
		case .poop: "poop"
		case .checkIn: "checkIn"
		case .edit(let entry): entry.id.uuidString
		}
	}
}

extension View {
	/// Opens the log flow over the whole screen. Every tab uses this, so none can skip a health question.
	func logCover(_ request: Binding<LogRequest?>) -> some View {
		modifier(LogCover(request: request))
	}
}

private struct LogCover: ViewModifier {
	@Binding var request: LogRequest?

	@Environment(EntryStore.self) private var store
	@Environment(LoggedEveryPoopAnswer.self) private var loggedEveryPoop
	@Environment(\.timeZone) private var timeZone

	func body(content: Content) -> some View {
		content.fullScreenCover(item: $request) { request in
			switch request {
			case .poop(let day): LogFlowView(at: day?.noon(in: timeZone), followUp: followUp, onSave: store.save)
			case .checkIn(let day): CheckInView(at: day?.noon(in: timeZone), followUp: followUp, onSave: store.save)
			case .edit(let entry): LogFlowView(editing: entry, followUp: followUp, onSave: store.save)
			}
		}
	}

	private func followUp(_ entry: Binding<LogEntry>) -> AnyView? {
		let now = Date.now
		let result = LogResult(
			for: entry.wrappedValue,
			in: store.entries,
			now: now,
			timeZone: timeZone,
			loggedEveryPoop: loggedEveryPoop.value(on: LocalDay(now, in: timeZone))
		)
		guard case .calm(let advice, let question) = result else { return nil }
		return AnyView(CalmResult(advice: advice, question: question) {
			entry.wrappedValue = entry.wrappedValue.answering($0)
		})
	}
}
