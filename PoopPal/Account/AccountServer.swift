import Foundation

/// Everything that accounts and backup need from the server.
/// Every call that takes an owner fails with `.signedOut` if a different person is signed in.
protocol AccountServer {
	/// The saved login on this phone. Reads no network, and the login may have expired.
	var signedInUser: UUID? { get }

	/// With a code, this also saves the new password. If that fails, a login can be left, and the caller must sign out.
	func signIn(with login: Login) async throws -> UUID
	/// Sends a code by email. The account does not work before `signIn` gets the code.
	/// If the email already has an account, nothing is sent, and the server does not say so.
	/// Fails with `.robotCheckFailed` if the token from `RobotCheck` is wrong, used, or older than 5 minutes.
	func signUp(email: String, password: String, robotToken: String) async throws
	/// Sends a new code. Like `signUp`, it does not say if the email has an account.
	/// So it also says nothing if the last email to this address was sent less than a minute ago. That code still works.
	func sendCode(to email: String, for purpose: CodePurpose, robotToken: String) async throws
	/// Always removes the login from this phone, even with no network.
	func signOut() async

	/// Nil means that the account does not exist, or that sign-up never finished.
	func profile(of owner: UUID) async throws -> Profile?
	/// Creates the profile, or changes the name and time zone of the one that exists.
	func saveProfile(of owner: UUID, name: String, timeZone: String) async throws
	/// Fails with `.nameNotAllowed` if the name holds an offensive word. `saveProfile` does too.
	func saveName(_ name: String, of owner: UUID) async throws
	func saveTimeZone(_ timeZone: String, of owner: UUID) async throws
	func saveSharingPaused(_ isPaused: Bool, of owner: UUID) async throws

	func upload(_ entry: LogEntry, owner: UUID) async throws
	func deleteEntry(_ id: LogEntry.ID, owner: UUID) async throws
	/// Tells friends about new poops. A failure is not worth reporting, because the log is already safe.
	func notifyFriends() async

	/// One page in ID order. An empty page means the end.
	func entries(of owner: UUID, after last: UUID?) async throws -> [DownloadedEntry]
	func deletedEntries(of owner: UUID, after last: UUID?) async throws -> [LogEntry.ID]

	/// Every way in which the signed-in person can sign in. Empty if the server does not answer.
	func loginKinds() async -> Set<LoginKind>
	/// Returns true if Apple's login was cancelled too.
	func deleteAccount(_ owner: UUID, appleCode: String?) async throws -> Bool
}

nonisolated enum ServerError: Error, Equatable {
	case noConnection
	/// The login is missing or expired. The person must sign in again.
	case signedOut
	/// The server does not accept this data, now or later. Other data can still work.
	case refused
	/// The name holds a word that the server does not allow.
	case nameNotAllowed
	/// The server does not say which of the two is wrong, or if the account exists.
	case wrongEmailOrPassword
	case emailNotConfirmed
	/// This is not an email address, or the server cannot send to it.
	case badEmail
	/// The code is wrong, used, or too old.
	case wrongCode
	case weakPassword
	/// The code was right, but the server did not confirm the new password. The account can then have no password.
	case passwordNotSaved
	/// Cloudflare did not confirm that this is a person, or the token was used or too old.
	case robotCheckFailed
	case tooManyTries
	/// A problem on the server. The same call can work later.
	case unavailable
}

nonisolated struct Profile: Equatable, Sendable {
	var name: String
	var timeZone: String
	var isSharingPaused = false
}

nonisolated struct DownloadedEntry: Equatable, Sendable {
	let id: UUID
	/// Nil if a newer version of the app saved something that this version does not know.
	let entry: LogEntry?
}
