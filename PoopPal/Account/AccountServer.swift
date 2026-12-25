import Foundation

/// Everything that accounts and backup need from the server.
/// Every call that takes an owner fails with `.signedOut` if a different person is signed in.
protocol AccountServer {
	/// The saved login on this phone. Reads no network, and the login may have expired.
	var signedInUser: UUID? { get }

	func signIn(with login: AppleLogin) async throws -> UUID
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

nonisolated struct AppleLogin: Equatable, Sendable {
	let idToken: String
	let nonce: String
	/// Apple sends the name only the first time.
	var name: String?
}
