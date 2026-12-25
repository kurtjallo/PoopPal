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
/// Until Apple confirmed the answer, the app checks again at each start, because a law can begin later, or a person can move.
struct AgeGate<Content: View>: View {
	@AppStorage("ageGroup") private var group: AgeGroup?
	@AppStorage("ageIsFromApple") private var isFromApple = false
	@State private var hasStarted = false
	@Environment(\.scenePhase) private var scenePhase
	@Environment(Account.self) private var account: Account?
	@ViewBuilder let content: () -> Content

	var body: some View {
		gate.onChange(of: scenePhase, initial: true) {
			// Apple's question needs a window. It also makes the app inactive for a moment, so this must run only once.
			guard scenePhase == .active, !hasStarted else { return }
			hasStarted = true
			if let group, !isFromApple { Task { await checkAgain(group) } }
		}
	}

	private func checkAgain(_ answer: AgeGroup) async {
		let check = await AgeCheck.ask()
		// The person can change the answer in the meantime.
		guard group == answer else { return }
		if case .open(let actual) = check.result(for: answer) {
			save(actual, from: check)
		} else {
			// The question comes back. Its next answer leads to a page that says why.
			group = nil
		}
	}

	private func save(_ group: AgeGroup, from check: AgeCheck) {
		isFromApple = check != .noAnswer
		self.group = group
	}

	@ViewBuilder private var gate: some View {
		switch group {
		case .adult: content()
		case .teen:
			content()
				.environment(\.ageGroup, .teen)
				.environment(\.askAgeAgain) { group = nil }
				// As in a build without a server.
				.environment(nil as Account?)
				.environment(nil as Friends?)
				.environment(nil as Notifications?)
				// Someone can sign in as an adult before Apple says that they are not. After that, no new log may leave the phone.
				.task { try? await account?.signOut(erasingLog: false) }
		case nil:
			AgeQuestion(onAnswer: save)
		}
	}
}

struct AgeQuestion: View {
	let onAnswer: (AgeGroup, AgeCheck) -> Void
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
			case .open(let group): onAnswer(group, check)
			case .tooYoung: isTooYoung = true
			case .notShared: isNotShared = true
			}
		}
	}
}

#Preview {
	AgeQuestion { _, _ in }
}
