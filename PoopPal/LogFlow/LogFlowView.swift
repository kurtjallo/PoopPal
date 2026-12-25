import SwiftUI

/// Returns calm content that replaces the celebration, or `nil` to celebrate as usual.
/// It runs again after every change to the entry. Writing to the binding saves the entry.
typealias LogFollowUp = (Binding<LogEntry>) -> AnyView?

/// Logs a poop in three taps. Show it as a full-screen cover.
/// Editing a check-in opens the check-in screen.
struct LogFlowView: View {
	private let start: LogFlow.Start
	private let time: Date?
	private let followUp: LogFollowUp
	private let onSave: (LogEntry) throws -> Void

	init(
		editing entry: LogEntry? = nil,
		at time: Date? = nil,
		followUp: @escaping LogFollowUp = { _ in nil },
		onSave: @escaping (LogEntry) throws -> Void
	) {
		start = if let entry { .editing(entry) } else { .poop }
		self.time = time
		self.followUp = followUp
		self.onSave = onSave
	}

	var body: some View {
		LogFlowScreen(flow: LogFlow(start, at: time), followUp: followUp, onSave: onSave)
	}
}

/// Saves symptoms without a poop. Show it as a full-screen cover.
struct CheckInView: View {
	private let time: Date?
	private let followUp: LogFollowUp
	private let onSave: (LogEntry) throws -> Void

	init(
		at time: Date? = nil,
		followUp: @escaping LogFollowUp = { _ in nil },
		onSave: @escaping (LogEntry) throws -> Void
	) {
		self.time = time
		self.followUp = followUp
		self.onSave = onSave
	}

	var body: some View {
		LogFlowScreen(flow: LogFlow(.checkIn, at: time), followUp: followUp, onSave: onSave)
	}
}

private struct LogFlowScreen: View {
	@State var flow: LogFlow
	let followUp: LogFollowUp
	let onSave: (LogEntry) throws -> Void

	@Environment(\.dismiss) private var dismiss
	@Environment(\.accessibilityReduceMotion) private var reduceMotion

	var body: some View {
		VStack(spacing: 0) {
			LogFlowTopBar(
				questionNumber: flow.questionNumber,
				goBack: flow.previousStep == nil ? nil : { flow.goBack() },
				close: { dismiss() }
			)
			ZStack {
				// The old screen goes at once. If it faded out on top, it would catch a quick next tap.
				content.transition(.asymmetric(insertion: .opacity, removal: .identity))
			}
			.frame(maxWidth: .infinity, maxHeight: .infinity)
		}
		.background(.screen)
		.foregroundStyle(.cocoa)
		.fontDesign(.rounded)
		.tint(.action)
		.animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: screenID)
		.sensoryFeedback(trigger: flow.step) { _, step in
			switch step {
			case .shape, .size, .color, .checkIn: .selection
			case .done: .impact(weight: .light)
			case .notSaved: nil
			}
		}
		.sensoryFeedback(.error, trigger: flow.failedSaves) { _, count in count > 0 }
	}

	@ViewBuilder private var content: some View {
		switch flow.step {
		case .shape:
			ShapeQuestion(selected: flow.shape) { flow.choose($0) }
		case .size:
			SizeQuestion(shape: flow.shape ?? .smoothSnake, selected: flow.size) { flow.choose($0) }
		case .color:
			StoolColorQuestion(shape: flow.shape ?? .smoothSnake, selected: flow.color) { flow.choose($0, save: onSave) }
		case .checkIn:
			CheckInQuestion(symptoms: flow.entry?.symptoms ?? [], isNew: flow.savedEntry == nil) { flow.checkIn($0, save: onSave) }
		case .notSaved(let entry):
			NotSavedPage(isRepeat: flow.failedSaves > 1) { flow.store(entry, save: onSave) }
		case .done(let entry):
			DonePage(
				entry: Binding(get: { flow.entry ?? entry }, set: { flow.store($0, save: onSave) }),
				isEditing: flow.isEditing,
				followUp: followUp,
				changeTime: { flow.changeTime(to: $0, save: onSave) },
				changeCheckIn: { flow.goBack() },
				close: { dismiss() }
			)
		}
	}

	/// Changes only when a different screen appears, not when the entry changes on the last screen.
	private var screenID: String {
		switch flow.step {
		case .shape: "shape"
		case .size: "size"
		case .color: "color"
		case .checkIn: "checkIn"
		case .notSaved: "notSaved"
		case .done: "done"
		}
	}
}

private struct LogFlowTopBar: View {
	let questionNumber: Int?
	let goBack: (() -> Void)?
	let close: () -> Void

	var body: some View {
		HStack(spacing: 8) {
			if let goBack {
				Button("Back", systemImage: "chevron.left", action: goBack)
					.accessibilityLabel("Back")
			}
			if let questionNumber {
				Capsule()
					.fill(.line)
					.overlay(alignment: .leading) {
						GeometryReader { space in
							Capsule()
								.fill(.progressYellow)
								.frame(width: space.size.width * Double(questionNumber) / 3)
						}
					}
					.frame(height: 14)
					.padding(.leading, goBack == nil ? 12 : 0)
					.accessibilityElement()
					.accessibilityLabel("Question \(questionNumber) of 3")
			} else {
				Spacer()
			}
			Button("Close", systemImage: "xmark", action: close)
				.accessibilityLabel("Close")
		}
		.labelStyle(TopBarIconStyle())
		.foregroundStyle(.mutedText)
		.padding(.horizontal, 10)
		.padding(.vertical, 8)
	}
}

private struct TopBarIconStyle: LabelStyle {
	func makeBody(configuration: Configuration) -> some View {
		configuration.icon
			.font(.system(size: 20, weight: .heavy))
			.frame(width: 44, height: 44)
			.contentShape(.rect)
	}
}

private let sampleEntry = LogEntry(
	kind: .poop(Poop(shape: .crackedLog, size: .large, color: .green)),
	occurredAt: .now.addingTimeInterval(-86_400)
)

#Preview("New log") {
	LogFlowView { _ in }
}

#Preview("Edit") {
	LogFlowView(editing: sampleEntry) { _ in }
}

#Preview("Check-in") {
	CheckInView { _ in }
}

#Preview("Save fails") {
	LogFlowView { _ in throw CocoaError(.fileWriteOutOfSpace) }
}

#Preview("Follow-up") {
	LogFlowView(followUp: { _ in AnyView(Text("A calm question goes here.").font(.screenTitle)) }) { _ in }
}
