import SwiftUI

struct ShapeQuestion: View {
	let selected: StoolShape?
	let choose: (StoolShape) -> Void

	var body: some View {
		QuestionPage("What did it look like?") {
			// Seven choices, so the last one gets a whole row.
			PictureGrid(choices: Array(StoolShape.allCases.dropLast())) { card($0) }
			card(.liquid, isWide: true)
		}
	}

	private func card(_ shape: StoolShape, isWide: Bool = false) -> some View {
		PictureCard(title: shape.title, isSelected: shape == selected, isWide: isWide) {
			StoolShapeArt(shape: shape, size: .large, color: .brown)
		} choose: {
			choose(shape)
		}
		.accessibilityLabel("\(shape.title). \(shape.pictureDescription)")
	}
}

struct SizeQuestion: View {
	let shape: StoolShape
	let selected: StoolSize?
	let choose: (StoolSize) -> Void

	var body: some View {
		QuestionPage("How big was it?") {
			ForEach(StoolSize.allCases, id: \.self) { size in
				PictureCard(title: size.title, isSelected: size == selected, isWide: true, height: 124) {
					StoolShapeArt(shape: shape, size: size, color: .brown)
				} choose: {
					choose(size)
				}
			}
		}
	}
}

struct StoolColorQuestion: View {
	let shape: StoolShape
	let selected: StoolColor?
	let choose: (StoolColor) -> Void

	var body: some View {
		QuestionPage("What color was it?") {
			PictureGrid(choices: StoolColor.allCases) { color in
				PictureCard(title: color.title, isSelected: color == selected) {
					StoolShapeArt(shape: shape, size: .large, color: color)
				} choose: {
					choose(color)
				}
			}
		}
	}
}

/// Two cards in a row, or one with very large text.
private struct PictureGrid<Choice: Hashable, Card: View>: View {
	let choices: [Choice]
	@ViewBuilder let card: (Choice) -> Card

	@Environment(\.dynamicTypeSize) private var textSize

	var body: some View {
		let column = GridItem(.flexible(), spacing: 12)
		LazyVGrid(columns: textSize.isAccessibilitySize ? [column] : [column, column], spacing: 12) {
			ForEach(choices, id: \.self) { card($0) }
		}
	}
}

private struct PictureCard<Picture: View>: View {
	let title: String
	let isSelected: Bool
	var isWide = false
	var height: CGFloat?
	@ViewBuilder let picture: Picture
	let choose: () -> Void

	var body: some View {
		let layout = isWide ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 8))
		Button(action: choose) {
			ViewThatFits(in: .horizontal) {
				layout { content }
				VStack(spacing: 8) { content }
			}
			.padding(12)
			.frame(maxWidth: .infinity, minHeight: height ?? (isWide ? 88 : 118))
			// The blue alone does not show the choice to everyone.
			.overlay(alignment: .topTrailing) {
				if isSelected {
					Image(systemName: "checkmark.circle.fill")
						.font(.system(size: 24, weight: .bold))
						.padding(8)
						.accessibilityHidden(true)
				}
			}
		}
		.buttonStyle(.card(isSelected: isSelected))
		.accessibilityAddTraits(isSelected ? .isSelected : [])
	}

	@ViewBuilder private var content: some View {
		picture.frame(width: height == nil ? 104 : 136)
		Text(title)
			.multilineTextAlignment(.center)
			.frame(minWidth: isWide ? 80 : nil, alignment: .leading)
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
		.bottomBar {
			Button("Save check-in") { save(symptoms) }
				.buttonStyle(.main)
				.disabled(symptoms.isEmpty && isNew)
		}
	}
}

struct SymptomChoices: View {
	@Binding var symptoms: Set<Symptom>

	var body: some View {
		VStack(spacing: 10) {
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
							.font(.system(size: 24, weight: .bold))
							.foregroundStyle(isSelected ? .action : .mutedText.opacity(0.6))
							.accessibilityHidden(true)
					}
					.padding(.horizontal, 16)
					.padding(.vertical, 12)
				}
				.buttonStyle(.card(isSelected: isSelected))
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
			VStack(alignment: .leading, spacing: 12) {
				Text(title)
					.font(.screenTitle)
					.accessibilityAddTraits(.isHeader)
					.accessibilityFocused($titleFocused)
				if let subtitle {
					Text(subtitle)
						.font(.reading)
						.foregroundStyle(.mutedText)
				}
				choices
			}
			.frame(maxWidth: .infinity, alignment: .leading)
			.padding(.horizontal, 22)
			.padding(.top, 4)
			.padding(.bottom, 16)
		}
		.onAppear { titleFocused = true }
	}
}
