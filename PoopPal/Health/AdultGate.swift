import SwiftUI

/// Shows the content only after you confirm that you are 18 or over. It asks once on each phone.
/// Where a law tells apps to check the age, Apple must agree with the answer.
struct AdultGate<Content: View>: View {
	@AppStorage("confirmedAdult") private var confirmedAdult = false
	/// Lasts until the app closes.
	@State private var isOpen = false
	@ViewBuilder let content: () -> Content

	var body: some View {
		if confirmedAdult || isOpen {
			content()
		} else {
			AdultConfirmationView { check in
				isOpen = check.opensApp
				confirmedAdult = check.isFinal
			}
		}
	}
}

struct AdultConfirmationView: View {
	let onAnswer: (AgeCheck) -> Void
	@State private var isUnder18 = false
	@State private var isNotShared = false
	@State private var isChecking = false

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
						Button("Yes, I am 18 or over", action: checkAge).buttonStyle(.main)
						Button("No, I am under 18") { isUnder18 = true }.buttonStyle(.outline)
					}
					.padding(.horizontal, 22)
					.padding(.vertical, 18)
				}
			}
		}
		.font(.reading)
		.disabled(isChecking)
		.alert("Your age range was not shared", isPresented: $isNotShared) {} message: {
			Text("The law where you are says that this app must check it. Tap Yes again to share it. If your iPhone does not ask, open the Settings app, and tap your name, Personal Information, and Age Range for Apps.")
		}
	}

	private func checkAge() {
		isChecking = true
		Task {
			let check = await AgeCheck.ask()
			isChecking = false
			isUnder18 = check == .under18
			isNotShared = check == .notShared
			onAnswer(check)
		}
	}
}

#Preview {
	AdultConfirmationView { _ in }
}
