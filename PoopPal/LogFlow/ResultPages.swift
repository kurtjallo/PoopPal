import SwiftUI

struct DonePage: View {
	private enum Editor: Identifiable {
		case time, symptoms
		var id: Self { self }
	}

	@Binding var entry: LogEntry
	let isEditing: Bool
	let followUp: LogFollowUp
	let changeTime: (Date) -> Void
	let changeCheckIn: () -> Void
	let close: () -> Void

	@State private var editor: Editor?

	var body: some View {
		CenteredPage {
			if let calmContent = followUp($entry) {
				calmContent
			} else {
				Celebration(title: title, isCheckIn: entry.poop == nil)
			}
			VStack(spacing: 4) {
				Text(entry.summary)
					.font(.supporting)
					.foregroundStyle(.mutedText)
				Button { editor = .time } label: {
					Label(entry.occurredAt.relativeText, systemImage: "pencil")
						.labelStyle(TrailingIconStyle())
						.font(.supporting)
						.foregroundStyle(.action)
						.frame(minHeight: 44)
						.contentShape(.rect)
				}
				.accessibilityLabel("Time: \(entry.occurredAt.relativeText)")
				.accessibilityHint("Changes the time")
			}
			.multilineTextAlignment(.center)
		} buttons: {
			Button("Done", action: close)
				.buttonStyle(.main)
			Button(entry.symptoms.isEmpty ? "Add symptoms" : "Change symptoms") {
				if entry.poop == nil { changeCheckIn() } else { editor = .symptoms }
			}
				.buttonStyle(.quiet)
		}
		.sheet(item: $editor) { editor in
			switch editor {
			case .time:
				EditorSheet(title: "When was it?") {
					DatePicker(
						"Time",
						selection: Binding(get: { entry.occurredAt }, set: { changeTime($0) }),
						in: ...Date.now
					)
					.datePickerStyle(.wheel)
					.labelsHidden()
					.frame(maxWidth: .infinity)
				}
				.presentationDetents([.medium, .large])
			case .symptoms:
				EditorSheet(title: "Any symptoms?") {
					SymptomChoices(symptoms: $entry.symptoms)
				}
			}
		}
	}

	private var title: String {
		if isEditing {
			"Changes saved"
		} else if entry.poop == nil {
			"Saved"
		} else {
			"Logged!"
		}
	}
}

private struct Celebration: View {
	let title: String
	let isCheckIn: Bool

	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@AccessibilityFocusState private var titleFocused: Bool
	@State private var hasAppeared = false

	var body: some View {
		VStack(spacing: 24) {
			if isCheckIn {
				Image(systemName: "checkmark.circle.fill")
					.font(.system(size: 72))
					.foregroundStyle(.action)
					.accessibilityHidden(true)
			} else {
				MascotView(mood: .happy)
					.frame(width: 220)
					.scaleEffect(hasAppeared || reduceMotion ? 1 : 0.9)
					.animation(.spring(duration: 0.35, bounce: 0.35), value: hasAppeared)
			}
			Text(title)
				.font(.system(.largeTitle, design: .rounded, weight: .heavy))
				.multilineTextAlignment(.center)
				.accessibilityAddTraits(.isHeader)
				.accessibilityFocused($titleFocused)
		}
		.onAppear {
			hasAppeared = true
			titleFocused = true
		}
	}
}

struct NotSavedPage: View {
	let isRepeat: Bool
	let retry: () -> Void

	@AccessibilityFocusState private var titleFocused: Bool

	var body: some View {
		CenteredPage {
			Image(systemName: "exclamationmark.triangle.fill")
				.font(.system(size: 60))
				.foregroundStyle(.mutedText)
				.accessibilityHidden(true)
			Text(isRepeat ? "Still not saved" : "That did not save")
				.font(.screenTitle)
				.accessibilityAddTraits(.isHeader)
				.accessibilityFocused($titleFocused)
			Text("Your answers are still here. Keep this screen open and try again.")
				.font(.supporting)
				.foregroundStyle(.mutedText)
		} buttons: {
			Button("Try again", action: retry)
				.buttonStyle(.main)
		}
		.multilineTextAlignment(.center)
		.onAppear { titleFocused = true }
	}
}

private struct EditorSheet<Content: View>: View {
	let title: String
	@ViewBuilder let content: Content

	@Environment(\.dismiss) private var dismiss

	var body: some View {
		QuestionPage(title) { content }
			.padding(.top, 16)
			.safeAreaInset(edge: .bottom, spacing: 0) {
				Button("Done") { dismiss() }
					.buttonStyle(.main)
					.padding(.horizontal, 22)
					.padding(.vertical, 12)
					.background(.screen)
			}
			.background(.screen)
			.foregroundStyle(.cocoa)
			.presentationDragIndicator(.visible)
	}
}

/// Centers short content and keeps the buttons low. Scrolls when large text does not fit.
private struct CenteredPage<Content: View, Buttons: View>: View {
	@ViewBuilder let content: Content
	@ViewBuilder let buttons: Buttons

	var body: some View {
		GeometryReader { space in
			ScrollView {
				VStack(spacing: 0) {
					Spacer(minLength: 0)
					VStack(spacing: 20) { content }
						.fixedSize(horizontal: false, vertical: true)
					Spacer(minLength: 24)
					VStack(spacing: 4) { buttons }
				}
				.padding(.horizontal, 22)
				.padding(.vertical, 12)
				.frame(maxWidth: .infinity, minHeight: space.size.height)
			}
			.scrollBounceBehavior(.basedOnSize)
		}
	}
}

private struct TrailingIconStyle: LabelStyle {
	func makeBody(configuration: Configuration) -> some View {
		HStack(spacing: 8) {
			configuration.title
			configuration.icon
		}
	}
}

private extension LogEntry {
	/// Such as "Smooth snake, medium, brown", with any symptoms on the next line.
	var summary: String {
		var lines: [String] = []
		if let poop {
			lines.append("\(poop.shape.title), \(poop.size.title.lowercased()), \(poop.color.title.lowercased())")
		}
		let names = Symptom.allCases.filter(symptoms.contains).map { $0.title.lowercased() }
		if !names.isEmpty {
			let list = names.formatted(.list(type: .and))
			lines.append(list.prefix(1).uppercased() + list.dropFirst())
		} else if poop == nil {
			lines.append("No symptoms")
		}
		return lines.joined(separator: "\n")
	}
}

private extension Date {
	/// Such as "Today at 2:30 PM".
	var relativeText: String {
		let formatter = DateFormatter()
		formatter.dateStyle = .medium
		formatter.timeStyle = .short
		formatter.doesRelativeDateFormatting = true
		return formatter.string(from: self)
	}
}
