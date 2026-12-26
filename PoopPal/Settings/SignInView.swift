import AuthenticationServices
import SwiftUI

/// Asks for consent, signs in, and then asks whatever else is needed. Closing it leaves you signed out.
struct SignInView: View {
	let account: Account
	var choices = SignInChoices.ours
	@Environment(\.dismiss) private var dismiss
	@Environment(\.webAuthenticationSession) private var webAuthenticationSession
	@State private var emailStep: EmailStep?
	@State private var email = ""
	@State private var nextCodeAt = Date.distantPast
	@State private var isBusy = false
	@State private var errorText: String?
	@State private var robotCheck = RobotCheck()

	var body: some View {
		NavigationStack {
			Group {
				switch account.question {
				case nil:
					if let emailStep {
						EmailSignIn(step: emailStep, email: $email, nextCodeAt: nextCodeAt, actions: emailActions)
					} else {
						ConsentStep(logCount: account.store.entries.count, lastLogin: account.lastLogin) {
							SignInButtons(
								choices: choices, onLogin: signIn, onAppleFailure: showAppleError,
								onGoogle: signInWithGoogle, onEmail: startEmail
							)
						}
					}
				case .name(let suggestion): NameForm(name: suggestion, onAnswer: saveName)
				case .replaceLog: replaceLogStep(onKeep: nil)
				case .keepLog: replaceLogStep(onKeep: keepLog)
				}
			}
			.disabled(isBusy)
			.overlay { if isBusy { WaitingCover(check: robotCheck) } }
			.toolbar {
				ToolbarItem(placement: .cancellationAction) {
					if let emailStep, account.question == nil {
						Button("Back") { self.emailStep = emailStep.previous }.disabled(isBusy)
					} else {
						Button("Not now", action: cancel).disabled(isBusy)
					}
				}
			}
		}
		.tint(.action)
		.interactiveDismissDisabled(isBusy || account.question != nil || emailStep != nil)
		.alert("That did not work", isPresented: Binding { errorText != nil } set: { if !$0 { errorText = nil } }) {
		} message: {
			Text(errorText ?? "")
		}
	}

	private func replaceLogStep(onKeep: (() -> Void)?) -> some View {
		ReplaceLogStep(
			entries: account.store.entries, waitingCount: account.waitingCount, lastLogin: account.lastLogin,
			onReplace: replaceLog, onKeep: onKeep
		)
	}

	private func signIn(_ login: Login) {
		run { try await account.signIn(with: login) }
	}

	private func signInWithGoogle(clientID: String) {
		run {
			let login = try await GoogleSignIn(clientID: clientID).login { page, scheme in
				try await webAuthenticationSession.authenticate(using: page, callbackURLScheme: scheme)
			}
			if let login { try await account.signIn(with: .google(login)) }
		}
	}

	private func saveName(_ name: String) {
		run { try await account.answerName(name) }
	}

	private func replaceLog() {
		run { try account.answerReplaceLog() }
	}

	private func keepLog() {
		run { try account.answerKeepLog() }
	}

	private func cancel() {
		isBusy = true
		Task {
			defer { isBusy = false }
			await account.cancelSignIn()
			dismiss()
		}
	}

	private func showAppleError(_ error: any Error) {
		if (error as? ASAuthorizationError)?.code == .canceled { return }
		errorText = "Apple did not finish the sign-in. Check that you are signed in to your Apple Account in the Settings app, and then try again."
	}

	private func run(_ step: @escaping () async throws -> Void) {
		isBusy = true
		Task {
			defer { isBusy = false }
			do {
				try await step()
				if account.phase == .signedIn { dismiss() }
			} catch is CancellationError {
				// The person closed the check for robots.
			} catch {
				errorText = Self.words(for: error)
			}
		}
	}

	/// Never shows the text of an error, because it can quote what the person typed.
	static func words(for error: any Error) -> String {
		switch error as? ServerError {
		case .nameNotAllowed: DisplayName.notAllowed
		case .noConnection: "There is no connection. Your log is safe on this phone. Try again later."
		case .wrongEmailOrPassword: "The email or the password is wrong. If you used Apple or Google before, go back and choose that."
		case .badEmail: "This email address does not work. Check it, and then try again."
		case .wrongCode: "This code is wrong or too old. Use the code from the newest email, or send a new one."
		case .weakPassword: "This password is too easy to guess. Choose a different one."
		case .passwordNotSaved: "The app could not confirm that your password was saved. Go back, tap \u{201C}Forgot password\u{201D}, and choose it again."
		case .robotCheckFailed: "We could not check that you are a person. Check your connection, and then try again."
		case .tooManyTries: "There were too many tries. Wait a few minutes, and then try again."
		default: "Something went wrong. Your log is safe on this phone. Try again later."
		}
	}
}

// MARK: Email and password

private extension SignInView {
	/// Only for the email pages, which let nothing else through.
	var address: String { cleanEmail(email) ?? "" }

	var emailActions: EmailActions {
		EmailActions(
			signUp: { password in
				run {
					try await account.signUp(email: address, password: password, robotToken: robotToken())
					codeWasSent(next: .newAccountCode(password: password))
				}
			},
			signIn: signInWithEmail,
			confirm: { code, password, purpose in
				signInAndForget(.email(address, .code(code, newPassword: password, purpose)))
			},
			sendCode: { purpose in
				run {
					try await account.sendCode(to: address, for: purpose, robotToken: robotToken())
					codeWasSent(next: purpose == .forgottenPassword ? .newPassword : nil)
				}
			},
			show: { emailStep = $0 }
		)
	}

	func robotToken() async throws -> String {
		// Without the page, this build has no email choice.
		guard let page = choices.robotCheckPage else { throw ServerError.unavailable }
		return try await robotCheck.token(from: page)
	}

	func startEmail() {
		emailStep = account.lastLogin == .email ? .signIn : .signUp
	}

	func signInWithEmail(password: String) {
		run {
			do {
				try await account.signIn(with: .email(address, .password(password, robotToken: robotToken())))
				emailStep = nil
			} catch ServerError.emailNotConfirmed {
				try await account.sendCode(to: address, for: .newAccount, robotToken: robotToken())
				codeWasSent(next: .newAccountCode(password: password))
			}
		}
	}

	/// The password goes away as soon as the sign-in worked.
	func signInAndForget(_ login: Login) {
		run {
			try await account.signIn(with: login)
			emailStep = nil
		}
	}

	func codeWasSent(next: EmailStep?) {
		nextCodeAt = .now + 60
		if let next { emailStep = next }
	}
}

private struct ConsentStep<Buttons: View>: View {
	let logCount: Int
	let lastLogin: LoginKind?
	@ViewBuilder let buttons: Buttons

	var body: some View {
		CardPage {
			MascotView(mood: .privacy)
				.frame(maxWidth: .infinity, maxHeight: 150)
			Text("Nothing is sent until you continue.").font(.heading).accessibilityAddTraits(.isHeader)
			PrivacyPoints()
			if logCount > 0 {
				Text("\(logCount == 1 ? "The log" : "All \(logCount) logs") on this phone will be added to your account.")
					.font(.reading)
			}
		}
		.pageBar("Backup")
		.bottomBar {
			VStack(spacing: 6) {
				Text("If you continue, you agree that we store this data for you.").font(.supporting)
				if let lastLogin {
					Text("You used \(lastLogin.title) last time.").font(.supporting.weight(.heavy))
				}
			}
			.multilineTextAlignment(.center)
			// Three buttons are below. Larger words here would leave a small iPhone no room for the page.
			.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
			buttons
		}
	}
}

private struct ReplaceLogStep: View {
	let entries: [LogEntry]
	let waitingCount: Int
	let lastLogin: LoginKind?
	let onReplace: () -> Void
	/// Nil if the log cannot be this person's.
	var onKeep: (() -> Void)?
	@State private var isConfirming = false

	var body: some View {
		CardPage {
			CardGroup {
				Text(onKeep == nil
					? "The log on this phone belongs to another account. To keep it private, the app will not add it to yours."
					: "The log on this phone belongs to an account that someone asked to delete on this phone. Add it to your account only if it is your log.")
					.font(.reading)
					.cardRow()
				if waitingCount > 0 {
					Text("\(waitingCount == 1 ? "1 change is" : "\(waitingCount) changes are") not in the other account's backup yet.")
						.font(.reading)
						.cardRow()
				}
			}
			if let lastLogin {
				CardGroup(title: "Is it your log?") {
					Text("The last sign-in on this phone used \(lastLogin.title). If that was you, tap Not now, and sign in the same way again.")
						.font(.reading)
						.cardRow()
				}
			}
			CardGroup(note: "Tap Not now to keep the log and stay signed out.") {
				if let onKeep {
					Button("It is my log. Add it to my account", action: onKeep).buttonStyle(.row(.action))
				}
				ExportLink(entries: entries)
				Button("Delete the log on this phone and continue", role: .destructive) { isConfirming = true }
					.buttonStyle(.row(.danger))
					.confirmationDialog("Delete the log on this phone?", isPresented: $isConfirming, titleVisibility: .visible) {
						Button("Delete the log", role: .destructive, action: onReplace)
					} message: {
						Text("The other account's backup does not change.")
					}
			}
		}
		.pageBar(onKeep == nil ? "Not your log" : "Is this your log?")
	}
}
