import SwiftUI

struct ColorQuestionView: View {
	let question: ColorQuestion
	let onAnswer: (ColorAnswer) -> Void

	var body: some View {
		QuestionScreen(title: question.title, detail: "Choose the first answer that fits.") {
			ForEach(question.answers, id: \.self) { answer in
				let text = answer.text(for: question)
				AnswerButton(title: text.title, detail: text.detail) { onAnswer(answer) }
			}
		}
	}
}

struct LoggedEveryPoopView: View {
	let onAnswer: (_ loggedEveryPoop: Bool) -> Void

	var body: some View {
		QuestionScreen(
			title: "Did you log every poop this week?",
			detail: "Your log shows fewer than 3 in the last 7 days."
		) {
			AnswerButton(title: "Yes, that is all of them") { onAnswer(true) }
			AnswerButton(title: "No, some are missing") { onAnswer(false) }
		}
	}
}

struct QuestionScreen<Answers: View>: View {
	let title: String
	let detail: String
	@ViewBuilder let answers: Answers

	var body: some View {
		ScrollView {
			VStack(alignment: .leading, spacing: 12) {
				Text(title)
					.font(.title.bold())
					.accessibilityAddTraits(.isHeader)
				Text(detail)
					.foregroundStyle(.secondary)
					.padding(.bottom, 12)
				answers
			}
			.frame(maxWidth: .infinity, alignment: .leading)
			.padding()
		}
		.scrollBounceBehavior(.basedOnSize)
	}
}

struct AnswerButton: View {
	let title: String
	var detail: String?
	let action: () -> Void

	var body: some View {
		Button(action: action) {
			VStack(alignment: .leading, spacing: 4) {
				Text(title)
					.font(.headline)
				if let detail {
					Text(detail)
						.font(.subheadline)
						.foregroundStyle(.secondary)
				}
			}
			.multilineTextAlignment(.leading)
			.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
			.padding()
			.background(.background.secondary, in: .rect(cornerRadius: 20))
			.contentShape(.rect)
		}
		.buttonStyle(.plain)
	}
}

private extension ColorQuestion {
	var title: String {
		switch self {
		case .red: "What could the red color be?"
		case .black: "What could the black color be?"
		}
	}
}

private extension ColorAnswer {
	func text(for question: ColorQuestion) -> (title: String, detail: String?) {
		switch self {
		case .blood: ("It looked like blood", nil)
		case .tarry: ("It was sticky, like tar", nil)
		case .medicine: ("Medicine or supplements", "Such as iron pills or Pepto-Bismol")
		case .food:
			switch question {
			case .red: ("Something I ate or drank", "Such as beets, cranberries, tomato juice, or red food coloring")
			case .black: ("Something I ate", "Such as blueberries or dark, leafy vegetables")
			}
		case .unknown: ("I don't know", nil)
		}
	}
}

#Preview("Red") {
	ColorQuestionView(question: .red) { _ in }
}

#Preview("Black") {
	ColorQuestionView(question: .black) { _ in }
}

#Preview("Every poop") {
	LoggedEveryPoopView { _ in }
}
