import SwiftUI

struct ShapeQuestion: View {
	let selected: StoolShape?
	let choose: (StoolShape) -> Void

	@Environment(\.dynamicTypeSize) private var typeSize

	var body: some View {
		QuestionPage("What did it look like?") {
			VStack(spacing: 6) {
				ForEach(StoolShape.allCases, id: \.self) { shape in
					let layout = typeSize.isAccessibilitySize
						? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
						: AnyLayout(HStackLayout(spacing: 16))
					Button { choose(shape) } label: {
						layout {
							StoolShapeArt(shape: shape, size: .large, color: .brown)
								.frame(width: 78, height: 42)
							Text(shape.title)
						}
						.padding(.horizontal, 16)
						.padding(.vertical, 12)
						.frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
					}
					.buttonStyle(.pictureCard(isSelected: shape == selected))
					.accessibilityLabel("\(shape.title). \(shape.pictureDescription)")
					.accessibilityAddTraits(shape == selected ? .isSelected : [])
				}
			}
		}
	}
}

struct SizeQuestion: View {
	let shape: StoolShape
	let selected: StoolSize?
	let choose: (StoolSize) -> Void

	@Environment(\.dynamicTypeSize) private var typeSize

	var body: some View {
		QuestionPage("How big was it?") {
			VStack(spacing: 14) {
				ForEach(StoolSize.allCases, id: \.self) { size in
					let layout = typeSize.isAccessibilitySize
						? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
						: AnyLayout(HStackLayout(spacing: 16))
					Button { choose(size) } label: {
						layout {
							Text(size.title)
								.frame(maxWidth: .infinity, alignment: .leading)
							StoolShapeArt(shape: shape, size: size, color: .brown)
								.frame(width: 130)
						}
						.padding(24)
						.frame(minHeight: 150)
					}
					.buttonStyle(.pictureCard(isSelected: size == selected, cornerRadius: 26))
					.accessibilityAddTraits(size == selected ? .isSelected : [])
				}
			}
		}
	}
}

struct StoolColorQuestion: View {
	let shape: StoolShape
	let selected: StoolColor?
	let choose: (StoolColor) -> Void

	@Environment(\.dynamicTypeSize) private var typeSize

	var body: some View {
		QuestionPage("What color was it?") {
			let column = GridItem(.flexible(), spacing: 14)
			LazyVGrid(columns: typeSize.isAccessibilitySize ? [column] : [column, column], spacing: 14) {
				ForEach(StoolColor.allCases, id: \.self) { color in
					Button { choose(color) } label: {
						VStack(spacing: 12) {
							StoolShapeArt(shape: shape, size: .large, color: color)
								.frame(width: 104)
							Text(color.title)
						}
						.padding(16)
						.frame(maxWidth: .infinity, minHeight: 150)
					}
					.buttonStyle(.pictureCard(isSelected: color == selected, cornerRadius: 26))
					.accessibilityAddTraits(color == selected ? .isSelected : [])
				}
			}
		}
	}
}

struct CheckInQuestion: View {
	@State var symptoms: Set<Symptom>
	/// A saved check-in can lose its last symptom, so a mistake can be corrected.
	let isNew: Bool
	let save: (Set<Symptom>) -> Void

	var body: some View {
		QuestionPage("How do you feel?", subtitle: "Save symptoms without a poop.") {
			SymptomChoices(symptoms: $symptoms)
				.sensoryFeedback(.selection, trigger: symptoms)
		}
		.safeAreaInset(edge: .bottom, spacing: 0) {
			Button("Save check-in") { save(symptoms) }
				.buttonStyle(.main)
				.disabled(symptoms.isEmpty && isNew)
				.padding(.horizontal, 22)
				.padding(.vertical, 12)
				.background(.screen)
		}
	}
}

struct SymptomChoices: View {
	@Binding var symptoms: Set<Symptom>

	var body: some View {
		VStack(spacing: 6) {
			ForEach(Symptom.allCases, id: \.self) { symptom in
				let isSelected = symptoms.contains(symptom)
				Button {
					symptoms.formSymmetricDifference([symptom])
				} label: {
					HStack(spacing: 12) {
						Text(symptom.title)
							.multilineTextAlignment(.leading)
							.frame(maxWidth: .infinity, alignment: .leading)
						Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
							.foregroundStyle(isSelected ? .action : .mutedText)
							.accessibilityHidden(true)
					}
					.padding(.horizontal, 16)
					.padding(.vertical, 12)
				}
				.buttonStyle(.pictureCard(isSelected: isSelected))
				.accessibilityAddTraits(isSelected ? .isSelected : [])
			}
		}
	}
}

struct QuestionPage<Choices: View>: View {
	let title: String
	let subtitle: String?
	@ViewBuilder let choices: Choices

	@AccessibilityFocusState private var titleFocused: Bool

	init(_ title: String, subtitle: String? = nil, @ViewBuilder choices: () -> Choices) {
		self.title = title
		self.subtitle = subtitle
		self.choices = choices()
	}

	var body: some View {
		ScrollView {
			VStack(alignment: .leading, spacing: 6) {
				Text(title)
					.font(.screenTitle)
					.accessibilityAddTraits(.isHeader)
					.accessibilityFocused($titleFocused)
				if let subtitle {
					Text(subtitle)
						.font(.supporting)
						.foregroundStyle(.mutedText)
				}
				choices.padding(.top, 12)
			}
			.frame(maxWidth: .infinity, alignment: .leading)
			.padding(.horizontal, 22)
			.padding(.vertical, 12)
		}
		.onAppear { titleFocused = true }
	}
}
