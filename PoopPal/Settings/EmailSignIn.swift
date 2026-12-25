import SwiftUI

/// The pages for an email and a password. The person types a code from an email, so no page opens from a link.
enum EmailStep: Equatable {
	case signUp, signIn, forgotPassword
	/// Holds the password until the code proves whose email it is.
	case newAccountCode(password: String)
	case newPassword

	var previous: EmailStep? {
		switch self {
		case .signUp, .signIn: nil
		case .forgotPassword: .signIn
		case .newAccountCode: .signUp
		case .newPassword: .forgotPassword
		}
	}
}

/// What the pages ask for. `SignInView` does the work.
struct EmailActions {
	let signUp: (_ password: String) -> Void
	let signIn: (_ password: String) -> Void
	let confirm: (_ code: String, _ password: String, CodePurpose) -> Void
	let sendCode: (CodePurpose) -> Void
	let show: (EmailStep) -> Void
}

struct EmailSignIn: View {
	let step: EmailStep
	@Binding var email: String
	/// The server sends one email each minute at most.
	let nextCodeAt: Date
	let actions: EmailActions

	var body: some View {
		// Each page has its own fields, so a typed password goes away with its page.
		switch step {
		case .signUp: PasswordPage(isNew: true, email: $email, actions: actions)
		case .signIn: PasswordPage(isNew: false, email: $email, actions: actions)
		case .forgotPassword: ForgotPasswordPage(email: $email, actions: actions)
		case .newAccountCode(let password): CodePage(password: password, email: email, nextCodeAt: nextCodeAt, actions: actions)
		case .newPassword: CodePage(password: nil, email: email, nextCodeAt: nextCodeAt, actions: actions)
		}
	}
}

/// Only finds typing mistakes. The code proves that the email is real.
nonisolated func cleanEmail(_ text: String) -> String? {
	let email = text.trimmingCharacters(in: .whitespacesAndNewlines)
	return email.wholeMatch(of: /[^\s@]+@[^\s@]+/) == nil ? nil : email
}

/// The code can come with spaces when someone pastes it.
nonisolated func cleanCode(_ text: String) -> String? {
	let code = text.filter { !$0.isWhitespace }
	return code.wholeMatch(of: /[0-9]{10}/) == nil ? nil : code
}

private struct PasswordPage: View {
	let isNew: Bool
	@Binding var email: String
	let actions: EmailActions
	@State private var password = ""

	private var isReady: Bool {
		cleanEmail(email) != nil && (isNew ? NewPassword.isAllowed(password) : !password.isEmpty)
	}

	var body: some View {
		CardPage {
			CardGroup(note: isNew ? NewPassword.rule : nil) {
				EmailField(email: $email)
				SecureField("Password", text: $password)
					.textContentType(isNew ? .newPassword : .password)
					.submitLabel(.done)
					.onSubmit(send)
					.fieldRow("Password")
			}
			Button(isNew ? "Create account" : "Sign in", action: send)
				.buttonStyle(.main)
				.disabled(!isReady)
			VStack(spacing: 4) {
				if isNew {
					Button("I already have an account") { actions.show(.signIn) }.buttonStyle(.quiet(.action))
				} else {
					Button("Forgot password") { actions.show(.forgotPassword) }.buttonStyle(.quiet(.action))
					Button("Create a new account") { actions.show(.signUp) }.buttonStyle(.quiet(.action))
				}
			}
		}
		.pageBar(isNew ? "New account" : "Sign in")
	}

	private func send() {
		if isReady { (isNew ? actions.signUp : actions.signIn)(password) }
	}
}

private struct ForgotPasswordPage: View {
	@Binding var email: String
	let actions: EmailActions

	var body: some View {
		CardPage {
			CardGroup(note: "We send a code to this email. With the code, you can choose a new password.") {
				EmailField(email: $email)
			}
			Button("Send the code") { actions.sendCode(.forgottenPassword) }
				.buttonStyle(.main)
				.disabled(cleanEmail(email) == nil)
		}
		.pageBar("Forgot password")
	}
}

private struct CodePage: View {
	/// Nil if the person chooses a new password here.
	let password: String?
	let email: String
	let nextCodeAt: Date
	let actions: EmailActions
	@State private var code = ""
	@State private var newPassword = ""

	private var purpose: CodePurpose { password == nil ? .forgottenPassword : .newAccount }
	private var isReady: Bool { cleanCode(code) != nil && (password != nil || NewPassword.isAllowed(newPassword)) }

	var body: some View {
		CardPage {
			// The server does not say if an email has an account, so neither does the app.
			Text(password == nil
				? "Check your email. If this address has an account, it gets a 10-digit code."
				: "Check your email. If this address is new here, it gets a 10-digit code.")
				.font(.reading)
			CardGroup(note: password == nil ? NewPassword.rule : nil) {
				if password == nil {
					// The iPhone saves the new password together with this email.
					TextField("Email", text: .constant(email))
						.textContentType(.username)
						.foregroundStyle(.mutedText)
						.disabled(true)
						.fieldRow("Email")
				} else {
					Text(verbatim: email).font(.cardTitle).foregroundStyle(.mutedText).cardRow()
				}
				TextField("Code", text: $code)
					.textContentType(.oneTimeCode)
					.keyboardType(.numberPad)
					.fieldRow("Code")
				if password == nil {
					SecureField("New password", text: $newPassword)
						.textContentType(.newPassword)
						.submitLabel(.done)
						.onSubmit(send)
						.fieldRow("New password")
				}
			}
			Button(password == nil ? "Save and sign in" : "Continue", action: send)
				.buttonStyle(.main)
				.disabled(!isReady)
			CardGroup(title: "No email?") {
				Text(password == nil
					? "Look in the spam folder. If you signed up with Apple and hid your email, go back and use Apple."
					: "Look in the spam folder. If you already have an account, you get no code. Sign in, or choose a new password.")
					.cardRow()
				SendAgainButton(nextCodeAt: nextCodeAt) { actions.sendCode(purpose) }
				if password != nil {
					Button("I already have an account") { actions.show(.signIn) }.buttonStyle(.row(.action))
				}
			}
		}
		.pageBar(password == nil ? "New password" : "Your code")
	}

	private func send() {
		if isReady, let code = cleanCode(code) { actions.confirm(code, password ?? newPassword, purpose) }
	}
}

private struct SendAgainButton: View {
	let nextCodeAt: Date
	let action: () -> Void

	var body: some View {
		TimelineView(.periodic(from: .now, by: 1)) { time in
			let seconds = Int(nextCodeAt.timeIntervalSince(time.date).rounded(.up))
			Button(seconds > 0 ? "Send a new code in \(seconds) s" : "Send a new code", action: action)
				.buttonStyle(.row(.action))
				.disabled(seconds > 0)
				.accessibilityLabel(seconds > 0 ? "Send a new code in \(seconds) seconds" : "Send a new code")
		}
	}
}

private struct EmailField: View {
	@Binding var email: String

	var body: some View {
		TextField("Email", text: $email)
			// The iPhone fills in a saved password only if the email is its user name.
			.textContentType(.username)
			.keyboardType(.emailAddress)
			.textInputAutocapitalization(.never)
			.autocorrectionDisabled()
			.fieldRow("Email")
	}
}

private extension View {
	/// The placeholder is the only name, and it goes away with the first letter.
	func fieldRow(_ name: String) -> some View {
		font(.cardTitle).accessibilityLabel(name).cardRow()
	}
}
