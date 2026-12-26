import Foundation

/// How a person signs in. The names are the ones that Supabase uses.
nonisolated enum LoginKind: String, Sendable {
	case apple, google, email

	var title: String {
		switch self {
		case .apple: "Apple"
		case .google: "Google"
		case .email: "email"
		}
	}
}

/// Everything that the server needs to sign one person in.
nonisolated enum Login: Equatable, Sendable {
	case apple(TokenLogin)
	case google(TokenLogin)
	case email(String, EmailProof)

	var kind: LoginKind {
		switch self {
		case .apple: .apple
		case .google: .google
		case .email: .email
		}
	}

	var suggestedName: String {
		switch self {
		case .apple(let login), .google(let login): login.name ?? ""
		case .email: ""
		}
	}
}

/// What Apple or Google signs for the app. It is used once and never saved.
nonisolated struct TokenLogin: Equatable, Sendable {
	let idToken: String
	let nonce: String
	/// Apple sends the name only the first time.
	var name: String?
	/// Only Google sends this. Supabase checks that it belongs to `idToken`.
	var accessToken: String?
}

nonisolated enum EmailProof: Equatable, Sendable {
	/// The server checks for robots here too, so nobody can try many passwords. `RobotCheck` makes the token.
	case password(String, robotToken: String)
	/// The password is saved only after the code proved whose email it is.
	case code(String, newPassword: String, CodePurpose)
}

nonisolated enum CodePurpose: Equatable, Sendable {
	case newAccount
	case forgottenPassword
}

/// The same rules as the server, which counts the bytes. It can still refuse a password that is easy to guess.
nonisolated enum NewPassword {
	/// Few people need the longer words, so they show only then.
	static func rule(for password: String) -> String {
		password.utf8.count > 72
			? "This password is too long. Letters such as é count as two, and an emoji counts as four or more."
			: "Use 8 to 72 characters."
	}

	static func isAllowed(_ password: String) -> Bool { password.count >= 8 && password.utf8.count <= 72 }
}

/// Apple is always there. This build hides a choice that has no setting in `Config/PoopPal.xcconfig`.
nonisolated struct SignInChoices {
	let googleClientID: String?
	/// Nil hides the choice of an email. The server sends no email without the check for robots.
	let robotCheckPage: RobotCheckPage?
	var hasEmail: Bool { robotCheckPage != nil }

	init(_ settings: [String: Any]) {
		let id = settings["GoogleClientID"] as? String ?? ""
		googleClientID = id.wholeMatch(of: /[A-Za-z0-9-]+\.apps\.googleusercontent\.com/) == nil ? nil : id
		robotCheckPage = settings["EmailSignIn"] as? String == "YES" ? RobotCheckPage(settings) : nil
	}

	static let ours = SignInChoices(Bundle.main.infoDictionary ?? [:])
}
