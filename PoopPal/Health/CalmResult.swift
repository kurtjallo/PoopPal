import SwiftUI

/// Replaces the celebration after a log that needs a question or advice.
struct CalmResult: View {
	let advice: [Advice]
	let question: ColorQuestion?
	let onAnswer: (ColorAnswer) -> Void

	@Environment(\.ageGroup) private var ageGroup
	@AccessibilityFocusState private var titleFocused: Bool
	@Environment(\.scrollToTop) private var scrollToTop
	@State private var seen: LogResult?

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
		// A change under a sheet counts when the sheet is gone. Before that, VoiceOver cannot leave the sheet.
		.onChange(of: scrollToTop == nil ? seen : .calm(advice: advice, question: question), initial: true) { _, new in
			seen = new
			scrollToTop?()
			titleFocused = true
		}
	}
}

#Preview {
	ScrollView {
		CalmResult(advice: [HealthRule.all[0].advice], question: .black) { _ in }
			.padding()
	}
}
