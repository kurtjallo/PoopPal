import SwiftUI

/// Replaces the celebration after a log that needs a question or advice.
struct CalmResult: View {
	let advice: [Advice]
	let question: ColorQuestion?
	let onAnswer: (ColorAnswer) -> Void

	@Environment(\.ageGroup) private var ageGroup
	@AccessibilityFocusState private var titleFocused: Bool

	var body: some View {
		VStack(spacing: 24) {
			Label("Your log is saved", systemImage: "checkmark.circle.fill")
				.font(.heading)
				.accessibilityAddTraits(.isHeader)
				.accessibilityFocused($titleFocused)
			if ageGroup == .teen {
				TellAnAdultCard()
			} else {
				ForEach(advice) { AdviceCard(advice: $0) }
				if let question {
					ColorQuestionView(question: question, onAnswer: onAnswer)
				}
			}
		}
		.onAppear { titleFocused = true }
		.onChange(of: question) { titleFocused = true }
	}
}

#Preview {
	ScrollView {
		CalmResult(advice: [HealthRule.all[0].advice], question: .black) { _ in }
			.padding()
	}
}
