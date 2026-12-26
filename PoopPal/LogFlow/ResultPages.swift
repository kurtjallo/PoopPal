import SwiftUI

extension EnvironmentValues {
	/// Shows the top of the page after a log. Nil while a sheet covers the page.
	@Entry var scrollToTop: (() -> Void)?
}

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
	@State private var isCovered = false
	@ScaledMetric(relativeTo: .title3) private var pencilSize = 18.0
	@Environment(\.dynamicTypeSize) private var textSize

	var body: some View {
		Group {
			if let calmContent = followUp($entry) {
				CenteredPage(isCovered: isCovered) {
					calmContent
					entryCard(.card)
					periodSwitch(.card)
				} buttons: {
					buttons(quietColor: .mutedText)
				}
			} else if entry.poop == nil {
				CenteredPage {
					SavedCheckIn(title: title)
					entryCard(.card)
					periodSwitch(.card)
				} buttons: {
					buttons(quietColor: .mutedText)
				}
			} else {
				CelebrationPage(title: title, mood: entry.isOnPeriod ? .cozy : .celebrating) {
					entryCard(.onYellow)
					periodSwitch(.onYellow)
					buttons(quietColor: .onHeader)
				}
			}
		}
		.onChange(of: editor?.id) { if editor != nil { isCovered = true } }
		.sheet(item: $editor, onDismiss: { isCovered = false }) { editor in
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
				// Next to very large text, half a screen would cut the wheel off.
				.presentationDetents(textSize.isAccessibilitySize ? [.large] : [.medium, .large])
			case .symptoms:
				EditorSheet(title: "Any symptoms?") {
					SymptomChoices(symptoms: $entry.symptoms)
				}
			}
		}
	}

	/// What you logged. A tap changes the time.
	private func entryCard(_ look: ChunkyLook) -> some View {
		Button { editor = .time } label: {
			HStack(spacing: 14) {
				if !textSize.isAccessibilitySize {
					EntryTile(entry: entry, color: look.edge == ChunkyLook.onYellow.edge ? .sunSoft : .line)
				}
				VStack(alignment: .leading, spacing: 2) {
					Text(entry.summary)
					Text(entry.occurredAt.relativeText)
						.font(.supporting)
						.foregroundStyle(.mutedText)
				}
				.multilineTextAlignment(.leading)
				.frame(maxWidth: .infinity, alignment: .leading)
				Image(systemName: "pencil")
					.font(.system(size: min(pencilSize, 30), weight: .black))
					.foregroundStyle(.action)
			}
			.padding(.horizontal, 14)
			.padding(.vertical, 12)
		}
		.buttonStyle(.card(look))
		.accessibilityLabel("\(entry.summary). Time: \(entry.occurredAt.relativeText)")
		.accessibilityHint("Changes the time")
	}

	private func periodSwitch(_ look: ChunkyLook) -> some View {
		Toggle(isOn: $entry.isOnPeriod) {
			VStack(alignment: .leading, spacing: 2) {
				Text("On my period").font(.cardTitle)
				Text("Friends never see this.").font(.supporting).foregroundStyle(.mutedText)
			}
		}
		.tint(.actionFill)
		.foregroundStyle(.cocoa)
		.cardRow()
		.chunky(look)
	}

	@ViewBuilder private func buttons(quietColor: Color) -> some View {
		Button("Done", action: close)
			.buttonStyle(.main)
		Button(entry.symptoms.isEmpty ? "Add symptoms" : "Change symptoms") {
			if entry.poop == nil { changeCheckIn() } else { editor = .symptoms }
		}
		.buttonStyle(.quiet(quietColor))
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

/// The big yellow moment after a log.
private struct CelebrationPage<Actions: View>: View {
	let title: String
	let mood: MascotView.Mood
	@ViewBuilder let actions: Actions

	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@AccessibilityFocusState private var titleFocused: Bool
	@State private var hasAppeared = false
	@State private var titleHeight: CGFloat = 75
	@State private var actionsHeight: CGFloat = 240
	@Environment(\.dynamicTypeSize) private var textSize

	var body: some View {
		let wordsHeight = titleHeight + actionsHeight
		let isShown = hasAppeared || reduceMotion
		GeometryReader { space in
			ScrollView {
				VStack(spacing: 0) {
					Text(title)
						.font(.baloo(title.count > 8 ? 44 : 60, .largeTitle))
						.foregroundStyle(.onHeader)
						.multilineTextAlignment(.center)
						// A single long word would break in the middle.
						.lineLimit(title.contains(" ") ? nil : 1)
						.minimumScaleFactor(0.4)
						.accessibilityAddTraits(.isHeader)
						.accessibilityFocused($titleFocused)
						.fixedSize(horizontal: false, vertical: true)
						.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { titleHeight = $0 }
						.scaleEffect(isShown ? 1 : 0.7)
					MascotView(mood: mood)
						.frame(height: textSize.isAccessibilitySize ? nil : max(180, space.size.height - wordsHeight))
						.scaleEffect(isShown ? 1 : 0.7, anchor: .bottom)
					VStack(spacing: 14) { actions }
						.padding(.vertical, 12)
						.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionsHeight = $0 }
				}
				.padding(.horizontal, 22)
				.frame(maxWidth: .infinity)
			}
			.scrollBounceBehavior(.basedOnSize)
		}
		.animation(.spring(duration: 0.45, bounce: 0.45), value: hasAppeared)
		.onAppear {
			hasAppeared = true
			titleFocused = true
		}
	}
}

private struct SavedCheckIn: View {
	let title: String
	@AccessibilityFocusState private var titleFocused: Bool

	var body: some View {
		VStack(spacing: 16) {
			Image(systemName: "checkmark.circle.fill")
				.font(.system(size: 84, weight: .bold))
				.foregroundStyle(.actionFill)
				.accessibilityHidden(true)
			Text(title)
				.font(.largeHeader)
				.multilineTextAlignment(.center)
				.accessibilityAddTraits(.isHeader)
				.accessibilityFocused($titleFocused)
		}
		.onAppear { titleFocused = true }
	}
}

struct NotSavedPage: View {
	let isRepeat: Bool
	/// False if the log holds a health answer.
	let showsMascot: Bool
	let retry: () -> Void

	@AccessibilityFocusState private var titleFocused: Bool

	var body: some View {
		CenteredPage {
			if showsMascot {
				MascotView(mood: .oops).frame(height: 240)
			} else {
				Image(systemName: "exclamationmark.triangle.fill")
					.font(.system(size: 60))
					.foregroundStyle(.mutedText)
					.accessibilityHidden(true)
			}
			Text(isRepeat ? "Still not saved" : "That did not save")
				.font(.screenTitle)
				.accessibilityAddTraits(.isHeader)
				.accessibilityFocused($titleFocused)
			Text("Your answers are still here. Keep this screen open and try again.")
				.font(.reading)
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
			.padding(.top, 24)
			.bottomBar { Button("Done") { dismiss() }.buttonStyle(.main) }
			.background(.screen)
			.foregroundStyle(.cocoa)
			.presentationDragIndicator(.visible)
	}
}

/// Centers short content and keeps the buttons low. Scrolls when large text does not fit.
private struct CenteredPage<Content: View, Buttons: View>: View {
	var isCovered = false
	@ViewBuilder let content: Content
	@ViewBuilder let buttons: Buttons

	@State private var position = ScrollPosition(edge: .top)

	var body: some View {
		GeometryReader { space in
			ScrollView {
				VStack(spacing: 0) {
					Spacer(minLength: 0)
					VStack(spacing: 20) { content }
						.fixedSize(horizontal: false, vertical: true)
					Spacer(minLength: 24)
					VStack(spacing: 14) { buttons }
				}
				.padding(.horizontal, 22)
				.padding(.vertical, 12)
				.frame(maxWidth: .infinity, minHeight: space.size.height)
				.environment(\.scrollToTop, isCovered ? nil : { position.scrollTo(edge: .top) })
			}
			.scrollPosition($position)
			.scrollBounceBehavior(.basedOnSize)
		}
	}
}

extension LogEntry {
	/// Such as "Smooth snake, medium, brown", with any symptoms and the period on the next lines.
	var summary: String {
		var lines: [String] = []
		if let poop {
			lines.append("\(poop.shape.title), \(poop.size.title.lowercased()), \(poop.color.title.lowercased())")
		}
		let names = Symptom.allCases.filter(symptoms.contains).map { $0.title.lowercased() }
		if !names.isEmpty {
			let list = names.formatted(.list(type: .and))
			lines.append(list.prefix(1).uppercased() + list.dropFirst())
		} else if poop == nil, !isOnPeriod {
			lines.append("No symptoms")
		}
		if isOnPeriod { lines.append("On my period") }
		return lines.joined(separator: "\n")
	}
}

extension Date {
	/// Such as "Today at 2:30 PM".
	var relativeText: String {
		let formatter = DateFormatter()
		formatter.dateStyle = .medium
		formatter.timeStyle = .short
		formatter.doesRelativeDateFormatting = true
		return formatter.string(from: self)
	}
}
