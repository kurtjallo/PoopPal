import SwiftUI

/// What the app offers depends on this. Someone from 13 to 17 gets the log, the calendar, and the patterns, all on this phone only.
/// Accounts, friends, and the health messages are for adults, because the sources of those messages describe adults.
nonisolated enum AgeGroup: String {
	case teen, adult
}

extension EnvironmentValues {
	@Entry var ageGroup = AgeGroup.adult
	/// False until the first age check of this start is done, so no log leaves the phone of someone who is under 18.
	@Entry var mayUseServer = false
	/// For someone who has turned 18.
	@Entry var askAgeAgain: () -> Void = {}
}

/// Shows the content only to someone who is 13 or over. It asks once on each phone.
/// Until Apple confirmed the answer, the app checks again at each start, because a law can begin later, or a person can move.
struct AgeGate<Content: View>: View {
	@AppStorage("ageGroup") private var group: AgeGroup?
	@AppStorage("ageFromApple") private var appleSaid: AgeCheck.Said?
	/// Why the app does not open.
	@State private var refusal: AgeCheck.Result?
	@State private var hasStarted = false
	@State private var isChecked = false
	@State private var isClosingAccount = false
	@Environment(\.scenePhase) private var scenePhase
	@Environment(Account.self) private var account: Account?
	@ViewBuilder let content: () -> Content

	var body: some View {
		gate.onChange(of: scenePhase, initial: true) {
			// Apple's question needs a window. It also makes the app inactive for a moment, so this must run only once.
			guard scenePhase == .active, !hasStarted else { return }
			hasStarted = true
			if let group, appleSaid == nil { Task { await check(group) } }
		}
	}

	private func check(_ answer: AgeGroup) async {
		let check = await AgeCheck.ask()
		let result = check.result(for: answer, before: appleSaid)
		appleSaid = check.said(before: appleSaid)
		if case .open(let actual) = result { (group, refusal) = (actual, nil) } else { (group, refusal) = (nil, result) }
		isChecked = true
	}

	@ViewBuilder private var gate: some View {
		switch group {
		case .adult: content().environment(\.mayUseServer, appleSaid == .adult || isChecked)
		case .teen:
			content()
				.environment(\.ageGroup, .teen)
				.environment(\.askAgeAgain) { group = nil }
				// As in a build without a server.
				.environment(nil as Account?)
				.environment(nil as Friends?)
				.environment(nil as Notifications?)
				// Someone can sign in as an adult before Apple says that they are not.
				// They must still be able to delete that account, but no new log may leave the phone.
				.task {
					guard let account, account.phase == .signedIn else { return }
					account.mayUpload = false
					isClosingAccount = true
				}
				.sheet(isPresented: $isClosingAccount) {
					Task { try? await account?.signOut(erasingLog: false) }
				} content: {
					if let account { DeleteAccountView(account: account, isTooYoung: true) }
				}
		case nil:
			AgeQuestion(refusal: $refusal, onAnswer: check)
		}
	}
}

struct AgeQuestion: View {
	@Binding var refusal: AgeCheck.Result?
	let onAnswer: (AgeGroup) async -> Void
	@State private var isChecking = false

	var body: some View {
		Group {
			if refusal == .tooYoung {
				HeaderPage(color: .calm) { _ in EmptyView() } content: {
					HealthQuestionCard(
						title: "PoopPal is for people who are 13 or over",
						detail: "If you are worried about your poop, talk to a parent or another adult you trust."
					) {
						Button("Go back") { refusal = nil }.buttonStyle(.outline)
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
						Button("18 or over") { answer(.adult) }.buttonStyle(.outline)
						Button("13 to 17") { answer(.teen) }.buttonStyle(.outline)
						Button("Under 13") { refusal = .tooYoung }.buttonStyle(.outline)
					}
					.padding(.horizontal, 22)
					.padding(.vertical, 18)
				}
			}
		}
		.font(.reading)
		.disabled(isChecking)
		.alert("Your age range was not shared", isPresented: Binding { refusal == .notShared } set: { if !$0 { refusal = nil } }) {
		} message: {
			Text("The law where you are says that this app must check it. Choose your age again to share it. If your iPhone does not ask, open the Settings app, and tap your name, Personal Information, and Age Range for Apps.")
		}
	}

	private func answer(_ group: AgeGroup) {
		isChecking = true
		Task {
			await onAnswer(group)
			isChecking = false
		}
	}
}

#Preview {
	AgeQuestion(refusal: .constant(nil)) { _ in }
}
