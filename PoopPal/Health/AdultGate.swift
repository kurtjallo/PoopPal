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
		Group {
			if isUnder18 {
				HeaderPage(color: .calm) { _ in EmptyView() } content: {
					HealthQuestionCard(
						title: "This app is for adults",
						detail: "The health messages are written for people who are 18 or over. If you are worried about your poop, talk to a parent, another adult you trust, or a doctor."
					) {
						Button("Go back") { isUnder18 = false }.buttonStyle(.outline)
					}
					.padding(.horizontal, 22)
					.padding(.vertical, 32)
				}
			} else {
				HeaderPage(color: .blue, hasTiles: true) { space in
					MascotHeader(mood: .hello, words: "Welcome to PoopPal!", height: space.free)
				} content: {
					HealthQuestionCard(
						title: "Are you 18 or over?",
						detail: "The health messages in this app are written for adults."
					) {
						Button("Yes, I am 18 or over", action: onConfirm).buttonStyle(.main)
						Button("No, I am under 18") { isUnder18 = true }.buttonStyle(.outline)
					}
					.padding(.horizontal, 22)
					.padding(.vertical, 18)
				}
			}
		}
		.font(.reading)
	}
}

#Preview {
	AdultConfirmationView {}
}
