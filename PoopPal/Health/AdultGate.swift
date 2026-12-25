import SwiftUI

/// Shows the content only after you confirm that you are 18 or over. It asks once on each phone.
struct AdultGate<Content: View>: View {
	@AppStorage("confirmedAdult") private var confirmedAdult = false
	@ViewBuilder let content: () -> Content

	var body: some View {
		if confirmedAdult {
			content()
		} else {
			AdultConfirmationView { confirmedAdult = true }
		}
	}
}

struct AdultConfirmationView: View {
	let onConfirm: () -> Void
	@State private var isUnder18 = false

	var body: some View {
		ScrollView {
			question
				.padding(.horizontal, 22)
				.padding(.vertical, 32)
		}
		.scrollBounceBehavior(.basedOnSize)
		.background(.screen)
		.fontDesign(.rounded)
	}

	@ViewBuilder private var question: some View {
		if isUnder18 {
			HealthQuestionCard(
				title: "This app is for adults",
				detail: "The health messages are written for people who are 18 or over. If you are worried about your poop, talk to a parent, another adult you trust, or a doctor."
			) {
				AnswerButton(title: "Go back") { isUnder18 = false }
			}
		} else {
			HealthQuestionCard(
				title: "Are you 18 or over?",
				detail: "The health messages in this app are written for adults."
			) {
				AnswerButton(title: "Yes, I am 18 or over", action: onConfirm)
				AnswerButton(title: "No, I am under 18") { isUnder18 = true }
			}
		}
	}
}

#Preview {
	AdultConfirmationView {}
}
