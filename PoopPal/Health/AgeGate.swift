import SwiftUI

/// What the app offers depends on this. Someone from 13 to 17 gets the log, the calendar, and the patterns, all on this phone only.
/// Accounts, friends, and the health messages are for adults, because the sources of those messages describe adults.
nonisolated enum AgeGroup: String {
	case teen, adult
}

extension EnvironmentValues {
	@Entry var ageGroup = AgeGroup.adult
	/// For someone who has turned 18.
	@Entry var askAgeAgain: () -> Void = {}
}

/// Shows the content only to someone who is 13 or over. It asks once on each phone.
struct AgeGate<Content: View>: View {
	@AppStorage("ageGroup") private var saved: AgeGroup?
	/// Lasts until the app closes.
	@State private var current: AgeGroup?
	@Environment(Account.self) private var account: Account?
	@ViewBuilder let content: () -> Content

	var body: some View {
		switch saved ?? current {
		case .adult: content()
		case .teen:
			content()
				.environment(\.ageGroup, .teen)
				.environment(\.askAgeAgain) { (saved, current) = (nil, nil) }
				// As in a build without a server.
				.environment(nil as Account?)
				.environment(nil as Friends?)
				.environment(nil as Notifications?)
				// Someone can sign in as an adult while Apple cannot be reached. After that, no new log may leave the phone.
				.task { try? await account?.signOut(erasingLog: false) }
		case nil:
			AgeQuestion { group, isFinal in
				current = group
				if isFinal { saved = group }
			}
		}
	}
}

struct AgeQuestion: View {
	let onAnswer: (_ group: AgeGroup, _ isFinal: Bool) -> Void
	@State private var isTooYoung = false
	@State private var isNotShared = false
	@State private var isChecking = false

	var body: some View {
		Group {
			if isTooYoung {
				HeaderPage(color: .calm) { _ in EmptyView() } content: {
					HealthQuestionCard(
						title: "PoopPal is for people who are 13 or over",
						detail: "If you are worried about your poop, talk to a parent or another adult you trust."
					) {
						Button("Go back") { isTooYoung = false }.buttonStyle(.outline)
					}
					.padding(.horizontal, 22)
					.padding(.vertical, 32)
				}
			} else {
				HeaderPage(color: .blue, hasTiles: true) { space in
					MascotHeader(mood: .hello, words: "Welcome to PoopPal!", height: space.free)
				} content: {
					HealthQuestionCard(title: "How old are you?", detail: "Your answer stays on this phone.") {
						// All three look the same, so none of them seems to be the right answer.
						Button("18 or over") { check(.adult) }.buttonStyle(.outline)
						Button("13 to 17") { check(.teen) }.buttonStyle(.outline)
						Button("Under 13") { isTooYoung = true }.buttonStyle(.outline)
					}
					.padding(.horizontal, 22)
					.padding(.vertical, 18)
				}
			}
		}
		.font(.reading)
		.disabled(isChecking)
		.alert("Your age range was not shared", isPresented: $isNotShared) {} message: {
			Text("The law where you are says that this app must check it. Choose your age again to share it. If your iPhone does not ask, open the Settings app, and tap your name, Personal Information, and Age Range for Apps.")
		}
	}

	private func check(_ answer: AgeGroup) {
		isChecking = true
		Task {
			let check = await AgeCheck.ask()
			isChecking = false
			switch check.result(for: answer) {
			case .open(let group, let isFinal): onAnswer(group, isFinal)
			case .tooYoung: isTooYoung = true
			case .notShared: isNotShared = true
			}
		}
	}
}

#Preview {
	AgeQuestion { _, _ in }
}
