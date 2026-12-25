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
		let isCelebration = celebratedEntry != nil
		VStack(spacing: 0) {
			LogFlowTopBar(
				questionNumber: flow.questionNumber,
				color: isCelebration ? .onHeader : .mutedText,
				goBack: flow.previousStep == nil ? nil : { flow.goBack() },
				close: { dismiss() }
			)
			ZStack {
				// The old screen goes at once. If it faded out on top, it would catch a quick next tap.
				content.transition(.asymmetric(insertion: .opacity, removal: .identity))
			}
			.frame(maxWidth: .infinity, maxHeight: .infinity)
		}
		.background(isCelebration ? .headerYellow : .screen)
		.foregroundStyle(.cocoa)
		.font(.reading)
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

	private func binding(_ entry: LogEntry) -> Binding<LogEntry> {
		Binding(get: { flow.entry ?? entry }, set: { flow.store($0, save: onSave) })
	}

	/// The saved poop, if nothing about it needs a question or advice.
	private var celebratedEntry: LogEntry? {
		guard case .done(let entry) = flow.step, entry.poop != nil, followUp(binding(entry)) == nil else { return nil }
		return entry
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
			NotSavedPage(
				isRepeat: flow.failedSaves > 1,
				showsMascot: entry.allowsMascot && followUp(binding(entry)) == nil
			) { flow.store(entry, save: onSave) }
		case .done(let entry):
			DonePage(
				entry: binding(entry),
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
	let color: Color
	let goBack: (() -> Void)?
	let close: () -> Void

	var body: some View {
		HStack(spacing: 8) {
			if let goBack {
				Button("Back", systemImage: "chevron.left", action: goBack)
					.accessibilityLabel("Back")
			} else {
				closeButton
			}
			if let questionNumber {
				ProgressBar(part: Double(questionNumber) / 3)
					.padding(.trailing, goBack == nil ? 12 : 0)
					.accessibilityElement()
					.accessibilityLabel("Question \(questionNumber) of 3")
			} else {
				Spacer()
			}
			if goBack != nil { closeButton }
		}
		.labelStyle(TopBarIconStyle())
		.foregroundStyle(color)
		.padding(.horizontal, 10)
		.padding(.vertical, 6)
	}

	private var closeButton: some View {
		Button("Close", systemImage: "xmark", action: close)
			.accessibilityLabel("Close")
	}
}

private struct ProgressBar: View {
	let part: Double

	var body: some View {
		Capsule()
			.fill(.line)
			.overlay(alignment: .leading) {
				GeometryReader { space in
					Capsule()
						.fill(.headerYellow)
						.overlay(alignment: .top) {
							Capsule().fill(.white.opacity(0.45)).frame(height: 5).padding(.horizontal, 9).padding(.top, 4)
						}
						.frame(width: space.size.width * part)
				}
			}
			.frame(height: 18)
	}
}

private struct TopBarIconStyle: LabelStyle {
	func makeBody(configuration: Configuration) -> some View {
		configuration.icon
			.font(.system(size: 22, weight: .black, design: .rounded))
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
