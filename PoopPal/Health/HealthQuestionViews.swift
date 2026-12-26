import SwiftUI

struct ColorQuestionView: View {
	let question: ColorQuestion
	/// Says which poop the question is about, when the screen does not show it.
	var occurredAt: Date?
	let onAnswer: (ColorAnswer) -> Void

	var body: some View {
		HealthQuestionCard(title: question.title, detail: detail) {
			ForEach(question.answers, id: \.self) { answer in
				let text = answer.text(for: question)
				AnswerButton(title: text.title, detail: text.detail) { onAnswer(answer) }
			}
		}
	}

	private var detail: String {
		let hint = "Choose the first answer that fits."
		return if let occurredAt { "\(occurredAt.relativeText). \(hint)" } else { hint }
	}
}

struct LoggedEveryPoopView: View {
	let onAnswer: (_ loggedEveryPoop: Bool) -> Void

	var body: some View {
		HealthQuestionCard(
			title: "Did you log every poop this week?",
			detail: "Your log shows fewer than 3 in the last 7 days."
		) {
			AnswerButton(title: "Yes, that is all of them") { onAnswer(true) }
			AnswerButton(title: "No, some are missing") { onAnswer(false) }
		}
	}
}

struct HealthQuestionCard<Answers: View>: View {
	let title: String
	let detail: String
	@ViewBuilder let answers: Answers

	var body: some View {
		VStack(alignment: .leading, spacing: 10) {
			Text(title)
				.font(.screenTitle)
				.accessibilityAddTraits(.isHeader)
			Text(detail)
				.font(.reading)
				.foregroundStyle(.mutedText)
				.padding(.bottom, 6)
			answers
		}
		.foregroundStyle(.cocoa)
		.multilineTextAlignment(.leading)
		.frame(maxWidth: .infinity, alignment: .leading)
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
					// At the largest size, "supplements" would break in the middle.
					.dynamicTypeSize(...DynamicTypeSize.accessibility4)
				if let detail {
					Text(detail)
						.font(.supporting)
						.foregroundStyle(.mutedText)
				}
			}
			.multilineTextAlignment(.leading)
			.frame(maxWidth: .infinity, alignment: .leading)
			.padding(.horizontal, 16)
			.padding(.vertical, 12)
		}
		.buttonStyle(.card())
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
