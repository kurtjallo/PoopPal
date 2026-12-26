import Foundation
@testable import PoopPal

/// Follows the rules of the real server: rows belong to one person, repeated uploads replace,
/// and a deleted ID never comes back.
final class FakeServer: AccountServer {
	struct Person {
		var profile: Profile?
		var entries: [UUID: LogEntry] = [:]
		var deleted: Set<UUID> = []
	}

	/// Everyone with an account. A new login adds a person.
	var people: [UUID: Person] = [:]
	/// Who signs in: by the token of Apple or Google, or by email.
	var users: [String: UUID] = [:]
	var kinds: [UUID: Set<LoginKind>] = [:]
	/// The saved passwords. An email without an account in `users` has not been confirmed yet.
	var passwords: [String: String] = [:]
	/// The newest code for each email.
	private(set) var codes: [String: String] = [:]
	/// Runs when a code has signed the person in, and before the new password is saved.
	var beforePasswordIsSaved: (() async throws -> Void)?
	var signedInUser: UUID?
	/// Runs after the login is gone from the phone, and before the server answers.
	var beforeSignOutArrives: (() async -> Void)?
	var pageSize = 2

	var failure: ServerError?
	var refusedEntries: Set<UUID> = []
	/// A newer version of the app saved these, so this version cannot read them.
	var unreadableEntries: Set<UUID> = []
	/// These calls reach the server, but the answer gets lost.
	var losesAnswers = false
	var beforeUpload: (() async throws -> Void)?
	var beforeDownload: (() throws -> Void)?

	/// Reads fail with this, but changes still work.
	var readFailure: ServerError?
	/// Runs after the server has made its answer, and before the answer arrives.
	var beforeProfileArrives: (() async throws -> Void)?
	var beforeFriendsArrive: (() async throws -> Void)?

	/// What each person shares: owner, then viewer.
	var levels: [UUID: [UUID: ShareLevel]] = [:]
	/// What a friend at the `times` level sees.
	var times: [UUID: Friend.Sharing] = [:]
	/// Open invites, by code.
	var invites: [String: UUID] = [:]
	var blocks: [UUID: Set<UUID>] = [:]
	var reports: [(reported: UUID, reason: String)] = []
	var acceptedCodes: [String] = []
	/// Whose phone it is, by token.
	var pushTokens: [String: UUID] = [:]
	var pushCalls: [String] = []

	private(set) var uploads: [(owner: UUID, id: UUID)] = []
	private(set) var notifications = 0
	private(set) var appleCodes: [String?] = []

	func signIn(with login: Login) async throws -> UUID {
		if let failure { throw failure }
		switch login {
		case .apple(let token), .google(let token): return start(token.idToken, login.kind)
		case .email(let email, .password(let password, _)):
			guard passwords[email] == password else { throw ServerError.wrongEmailOrPassword }
			guard users[email] != nil else { throw ServerError.emailNotConfirmed }
			return start(email, .email)
		case .email(let email, .code(let code, let password, let purpose)):
			guard codes[email] == code else { throw ServerError.wrongCode }
			codes[email] = nil
			// It can be from someone who signed up with an email that is not theirs.
			if purpose == .newAccount { passwords[email] = nil }
			let user = start(email, .email)
			try await beforePasswordIsSaved?()
			passwords[email] = password
			return user
		}
	}

	private func start(_ key: String, _ kind: LoginKind) -> UUID {
		let user = users[key] ?? UUID()
		users[key] = user
		kinds[user, default: []].insert(kind)
		people[user] = people[user] ?? Person()
		signedInUser = user
		return user
	}

	func signUp(email: String, password: String, robotToken: String) async throws {
		if let failure { throw failure }
		if users[email] != nil { return }
		// Like the real server, a second sign-up does not change the password.
		passwords[email] = passwords[email] ?? password
		codes[email] = newCode()
	}

	func sendCode(to email: String, for purpose: CodePurpose, robotToken: String) async throws {
		if let failure { throw failure }
		let isConfirmed = users[email] != nil
		if purpose == .newAccount ? !isConfirmed && passwords[email] != nil : isConfirmed { codes[email] = newCode() }
	}

	private func newCode() -> String { String(Int.random(in: 1_000_000_000...9_999_999_999)) }

	/// False if the question about the logins gets no answer.
	var tellsLoginKinds = true
	func loginKinds() async -> Set<LoginKind> { tellsLoginKinds ? signedInUser.flatMap { kinds[$0] } ?? [] : [] }

	func signOut() async {
		signedInUser = nil
		await beforeSignOutArrives?()
	}

	func profile(of owner: UUID) async throws -> Profile? {
		try check(owner)
		if let readFailure { throw readFailure }
		let answer = people[owner]?.profile
		try await beforeProfileArrives?()
		return answer
	}

	func saveProfile(of owner: UUID, name: String, timeZone: String) async throws {
		try check(owner)
		people[owner]?.profile = Profile(name: name, timeZone: timeZone)
	}

	func saveName(_ name: String, of owner: UUID) async throws {
		try check(owner)
		people[owner]?.profile?.name = name
		if losesAnswers { throw ServerError.noConnection }
	}

	func saveTimeZone(_ timeZone: String, of owner: UUID) async throws {
		try check(owner)
		people[owner]?.profile?.timeZone = timeZone
	}

	func saveSharingPaused(_ isPaused: Bool, of owner: UUID) async throws {
		try check(owner)
		people[owner]?.profile?.isSharingPaused = isPaused
		if losesAnswers { throw ServerError.noConnection }
	}

	func upload(_ entry: LogEntry, owner: UUID) async throws {
		try check(owner)
		try await beforeUpload?()
		if refusedEntries.contains(entry.id) { throw ServerError.refused }
		uploads.append((owner, entry.id))
		if people[owner]?.deleted.contains(entry.id) == false { people[owner]?.entries[entry.id] = entry }
		if losesAnswers { throw ServerError.noConnection }
	}

	func deleteEntry(_ id: LogEntry.ID, owner: UUID) async throws {
		try check(owner)
		people[owner]?.entries[id] = nil
		people[owner]?.deleted.insert(id)
	}

	func notifyFriends() async { notifications += 1 }

	func entries(of owner: UUID, after last: UUID?) async throws -> [DownloadedEntry] {
		try check(owner)
		try beforeDownload?()
		return page(people[owner]!.entries.keys, after: last).map {
			DownloadedEntry(id: $0, entry: unreadableEntries.contains($0) ? nil : people[owner]!.entries[$0])
		}
	}

	func deletedEntries(of owner: UUID, after last: UUID?) async throws -> [LogEntry.ID] {
		try check(owner)
		return page(people[owner]!.deleted, after: last)
	}

	func deleteAccount(_ owner: UUID, appleCode: String?) async throws -> Bool {
		try check(owner)
		appleCodes.append(appleCode)
		people[owner] = nil
		if losesAnswers { throw ServerError.noConnection }
		return appleCode != nil
	}

	func check(_ owner: UUID) throws {
		if let failure { throw failure }
		guard signedInUser == owner else { throw ServerError.signedOut }
	}

	private func page(_ ids: some Sequence<UUID>, after last: UUID?) -> [UUID] {
		let sorted = ids.sorted { $0.uuidString < $1.uuidString }
		return Array(sorted.filter { last == nil || $0.uuidString > last!.uuidString }.prefix(pageSize))
	}
}
