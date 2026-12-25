import Foundation
import Supabase
import Synchronization
import Testing
@testable import PoopPal

nonisolated private let settings = ProcessInfo.processInfo.environment

/// Throws, so a broken invite fails the test and cannot end it early.
private func inviteCode(in link: URL) throws -> String {
	guard case .code(let code) = InviteLinks(domain: nil).open(link) else {
		throw LocalStack.Failure(message: "The app cannot read its own invite link")
	}
	return code
}

/// The app's own code against a complete Supabase. Only Apple and Google are fake.
/// `supabase/tests/local-stack.mjs` starts everything and runs this suite.
@Suite(.enabled(if: settings["LOCAL_STACK_URL"] != nil, "Run supabase/tests/local-stack.mjs"), .serialized)
struct LocalStackTests {
	private let stack = LocalStack()
	private let alex = Person("Alex")
	private let bo = Person("Bo")

	/// Whole milliseconds, which is what the server gets.
	private let earlier = Date(timeIntervalSince1970: 1_790_000_000.125)
	private var now: Date { Date(timeIntervalSince1970: Date.now.timeIntervalSince1970.rounded(.down) + 0.125) }

	private func poop(at date: Date, color: StoolColor = .brown) -> LogEntry {
		LogEntry(kind: .poop(Poop(shape: .smoothSnake, size: .medium, color: color)), occurredAt: date)
	}

	// MARK: Backup

	@Test func `nothing is uploaded before consent, and the whole log after it, once`() async throws {
		let phone = try stack.phone()
		var bloody = LogEntry(
			kind: .poop(Poop(shape: .liquid, size: .large, color: .red, colorCause: .food)), occurredAt: earlier,
			timeZone: try #require(TimeZone(identifier: "Pacific/Kiritimati")), symptoms: [.visibleBlood, .straining]
		)
		let log = [bloody, LogEntry(kind: .checkIn, occurredAt: earlier + 60, symptoms: [.fever]), poop(at: now)]
		for entry in log { try phone.store.save(entry) }
		try await stack.loseAnswer(ofUpload: 0)

		await phone.account.appOpened()
		await phone.account.waitForSync()
		try await phone.account.signIn(with: stack.login(alex))
		#expect(phone.account.question == .name(suggestion: alex.name))
		await phone.account.appOpened()
		await phone.account.waitForSync()
		let me = try #require(phone.server.signedInUser)
		#expect(try await stack.uploads() == 0)
		#expect(try await stack.sql("select count(*) from entries where owner_id = '\(me)'") == "0")

		try await phone.account.answerName(alex.name)
		await phone.account.waitForSync()
		#expect(phone.account.waitingCount == 0)
		#expect(try await phone.backup() == Set(log))

		for entry in log { try await phone.server.upload(entry, owner: me) }
		#expect(try await phone.backup() == Set(log))
		bloody.symptoms = []
		try phone.store.save(bloody)
		await phone.sync()
		#expect(try await phone.backup() == Set(phone.store.entries))
		#expect(try await stack.sql("select count(*) from entries where owner_id = '\(me)'") == "3")
	}

	@Test func `an Apple login works only with the secret of the phone that asked for it`() async throws {
		let phone = try stack.phone()
		let token = try await stack.token(alex, from: .apple)
		let login = TokenLogin(idToken: token.idToken, nonce: Nonce().value, name: token.name)
		await #expect(throws: ServerError.self) { try await phone.account.signIn(with: .apple(login)) }
		#expect(phone.account.phase == .signedOut)
		#expect(phone.account.question == nil)
	}

	// MARK: Google

	@Test func `a Google login works only with its own secret and its own access token`() async throws {
		let phone = try stack.phone()
		let token = try await stack.token(alex, from: .google)
		var wrong = token
		wrong.accessToken = "another"
		await #expect(throws: ServerError.self) { try await phone.account.signIn(with: .google(wrong)) }
		wrong = TokenLogin(idToken: token.idToken, nonce: Nonce().value, accessToken: token.accessToken)
		await #expect(throws: ServerError.self) { try await phone.account.signIn(with: .google(wrong)) }
		#expect(phone.server.signedInUser == nil)

		try await phone.account.signIn(with: .google(token))
		#expect(phone.account.question == .name(suggestion: alex.name))
		#expect(await phone.server.loginKinds() == [.google])
	}

	// MARK: Email and password

	@Test func `an email account works only after the code, and then on every phone`() async throws {
		let phone = try stack.phone()
		let password = "correct horse"
		try await phone.account.signUp(email: alex.email, password: password)
		let code = try await stack.code(for: alex)
		await #expect(throws: ServerError.emailNotConfirmed) {
			try await phone.account.signIn(with: .email(alex.email, .password(password)))
		}
		await #expect(throws: ServerError.tooManyTries) { try await phone.account.sendCode(to: alex.email, for: .newAccount) }
		let wrong = code == "123456" ? "654321" : "123456"
		await #expect(throws: ServerError.wrongCode) {
			try await phone.account.signIn(with: .email(alex.email, .code(wrong, newPassword: password, .newAccount)))
		}
		#expect(phone.server.signedInUser == nil)

		// A minute later, a new code replaces the old one.
		try await stack.letAMinutePass(for: alex)
		try await phone.account.sendCode(to: alex.email, for: .newAccount)
		let newCode = try await stack.code(for: alex, email: 2)
		try await phone.account.signIn(with: .email(alex.email, .code(newCode, newPassword: password, .newAccount)))
		#expect(phone.account.question == .name(suggestion: ""))
		try await phone.account.answerName(alex.name)
		await phone.account.waitForSync()
		#expect(phone.account.phase == .signedIn)
		#expect(await phone.server.loginKinds() == [.email])

		let second = try stack.phone()
		await #expect(throws: ServerError.wrongEmailOrPassword) {
			try await second.account.signIn(with: .email(alex.email, .password("wrong horse")))
		}
		await #expect(throws: ServerError.wrongCode) {
			try await second.account.signIn(with: .email(alex.email, .code(newCode, newPassword: "stolen horse", .newAccount)))
		}
		try await second.account.signIn(with: .email(alex.email, .password(password)))
		#expect(second.account.phase == .signedIn)
		#expect(second.owner == phone.owner)
	}

	@Test func `a person who signed up with your email first gets no working password`() async throws {
		let phone = try stack.phone()
		try await phone.account.signUp(email: alex.email, password: "their password")
		_ = try await stack.code(for: alex)
		try await stack.letAMinutePass(for: alex)
		try await phone.account.signUp(email: alex.email, password: "my password")
		let code = try await stack.code(for: alex, email: 2)
		try await phone.account.signIn(with: .email(alex.email, .code(code, newPassword: "my password", .newAccount)))

		let other = try stack.phone()
		await #expect(throws: ServerError.wrongEmailOrPassword) {
			try await other.account.signIn(with: .email(alex.email, .password("their password")))
		}
		try await other.account.signIn(with: .email(alex.email, .password("my password")))
	}

	@Test func `the server does not say if an email has an account`() async throws {
		let phone = try stack.phone()
		try await stack.signUp(phone, as: alex, password: "correct horse")
		let other = try stack.phone()
		// The app would hide this error, so the test asks the login service itself.
		try await other.server.client.auth.signUp(email: alex.email, password: "wrong horse")
		try await other.account.sendCode(to: bo.email, for: .forgottenPassword)
		try await other.account.sendCode(to: bo.email, for: .newAccount)
		await #expect(throws: ServerError.wrongEmailOrPassword) {
			try await other.account.signIn(with: .email(bo.email, .password("correct horse")))
		}
		#expect(try await stack.emails(for: alex).count == 1)
		#expect(try await stack.emails(for: bo).isEmpty)
	}

	@Test func `a code sets a new password, and the old one stops working`() async throws {
		let phone = try stack.phone()
		try await stack.signUp(phone, as: alex, password: "old password")
		let entry = poop(at: earlier)
		try phone.store.save(entry)
		await phone.sync()
		try await phone.account.signOut(erasingLog: false)

		try await phone.account.sendCode(to: alex.email, for: .forgottenPassword)
		let code = try await stack.code(for: alex, email: 2)
		// The app closes after the code, and before the new password is saved.
		let halfway = try stack.phone(store: phone.store)
		halfway.defaults.set(true, forKey: "hasUnfinishedSignIn")
		try await halfway.server.client.auth.verifyOTP(email: alex.email, token: code, type: .recovery)
		#expect(halfway.server.signedInUser == phone.owner)
		let restarted = try stack.phone(login: halfway.login, store: phone.store, defaults: halfway.defaults)
		#expect(restarted.account.phase == .signedOut)
		await restarted.account.appOpened()
		#expect(restarted.server.signedInUser == nil)

		try await stack.letAMinutePass(for: alex)
		try await phone.account.sendCode(to: alex.email, for: .forgottenPassword)
		let newCode = try await stack.code(for: alex, email: 3)
		try await phone.account.signIn(with: .email(alex.email, .code(newCode, newPassword: "new password", .forgottenPassword)))
		#expect(phone.account.phase == .signedIn)
		#expect(try await phone.backup() == [entry])

		let second = try stack.phone()
		await #expect(throws: ServerError.wrongEmailOrPassword) {
			try await second.account.signIn(with: .email(alex.email, .password("old password")))
		}
		try await second.account.signIn(with: .email(alex.email, .password("new password")))
		#expect(second.account.phase == .signedIn)
	}

	@Test func `Google and a password lead to the same account, and deleting it leaves nothing`() async throws {
		let phone = try stack.phone()
		try await stack.signUp(phone, as: alex, password: "correct horse")
		let owner = phone.owner
		try await phone.account.signOut(erasingLog: false)
		try await phone.account.signIn(with: stack.login(alex, from: .google))
		#expect(phone.account.phase == .signedIn)
		#expect(phone.owner == owner)
		#expect(await phone.server.loginKinds() == [.email, .google])
		#expect(await phone.account.usesApple() == false)

		// A code that nobody used yet.
		try await stack.letAMinutePass(for: alex)
		try await phone.server.sendCode(to: alex.email, for: .forgottenPassword)
		let traces = [owner.uuidString, alex.name, alex.email, alex.appleID]
		#expect(try await stack.tables(with: traces).contains("auth.one_time_tokens"))
		try await stack.appleBehaves()
		#expect(try await phone.account.deleteAccount(appleCode: nil) == false)
		#expect(try await stack.appleCalls().isEmpty)
		#expect(try await stack.tables(with: traces) == [])
	}

	// MARK: More about the backup

	@Test func `a second phone gets a log of more than 1,000 entries, with exact times and deletions`() async throws {
		let first = try stack.phone()
		// Fills the phone in one step. Signing in then marks everything for upload, as for any log.
		let log = (0..<1005).map { poop(at: earlier + Double($0) * 60.007) }
		try first.store.importBackup(log, deleted: [])
		try await stack.signIn(first, as: alex)
		#expect(first.account.waitingCount == 0)

		let second = try stack.phone()
		try await stack.signIn(second, as: alex)
		#expect(second.store.entries.count == 1005)
		#expect(second.log == Set(log.map(Row.init)))
		#expect(second.account.waitingCount == 0)

		let deleted = Set(log.prefix(3).map(\.id))
		for id in deleted { try first.store.delete(id: id) }
		await first.sync()
		await second.account.appOpened()
		await second.account.waitForSync()
		let third = try stack.phone()
		try await stack.signIn(third, as: alex)
		let rest = Set(log.dropFirst(3).map(Row.init))
		#expect(second.log == rest)
		#expect(third.log == rest)

		// An upload that comes after the deletion changes nothing.
		try await second.server.upload(log[0], owner: second.owner)
		#expect(try await second.backup().count == 1002)
	}

	@Test func `an expired login renews itself`() async throws {
		let phone = try stack.phone()
		try await stack.signIn(phone, as: alex)
		try phone.expireLogin()
		let entry = poop(at: earlier)
		try phone.store.save(entry)
		await phone.sync()
		#expect(phone.account.phase == .signedIn)
		#expect(try await phone.backup() == [entry])
		#expect(phone.server.client.auth.currentSession?.isExpired == false)
	}

	@Test func `a login that the server ended signs you out and keeps the log`() async throws {
		let phone = try stack.phone()
		try await stack.signIn(phone, as: alex)
		_ = try await stack.sql("delete from auth.sessions where user_id = '\(phone.owner)'")
		try phone.expireLogin()
		let entry = poop(at: earlier)
		try phone.store.save(entry)
		await phone.sync()
		#expect(phone.account.phase == .signedOut)
		#expect(phone.account.isBackupPaused)
		#expect(phone.store.entries == [entry])

		try await phone.account.signIn(with: stack.login(alex))
		await phone.account.waitForSync()
		#expect(try await phone.backup() == [entry])
	}

	@Test func `a connection lost in the middle of an upload loses and repeats nothing`() async throws {
		let phone = try stack.phone()
		try await stack.signIn(phone, as: alex)
		let log = (0..<30).map { poop(at: earlier + Double($0) * 60) }
		for entry in log { try phone.store.save(entry) }

		// The server saves the tenth log, but the phone never hears about it.
		try await stack.loseAnswer(ofUpload: 10)
		await phone.sync()
		#expect(phone.account.backup == .waitingForConnection)
		#expect(phone.account.waitingCount == 21)
		#expect(try await stack.sql("select count(*) from entries where owner_id = '\(phone.owner)'") == "10")

		await phone.sync()
		#expect(phone.account.backup == .waitingForConnection)
		try await stack.restoreConnection()
		await phone.sync()
		#expect(phone.account.waitingCount == 0)
		#expect(try await phone.backup() == Set(log))
	}

	// MARK: Friends

	@Test func `two people invite, share at each level, pause, report, and block`() async throws {
		let (a, b) = try (stack.phone(), stack.phone())
		try await stack.signIn(a, as: alex)
		try await stack.signIn(b, as: bo)
		func bosView() async throws -> Friend.Sharing? {
			await b.friends.refresh()
			return try #require(b.friends.list).first { $0.id == a.owner }?.sharing
		}

		let code = try inviteCode(in: try await a.friends.createInvite())
		let added = try #require(try await b.friends.accept(code: code))
		#expect(added.name == alex.name)
		#expect(added.myLevel == .times)
		await #expect(throws: ServerError.refused) { try await b.friends.accept(code: code) }

		let time = now
		try a.store.save(LogEntry(kind: poop(at: time).kind, occurredAt: time, symptoms: [.fever]))
		await a.sync()
		await a.friends.refresh()
		let bosEntry = try #require(a.friends.friend(b.owner))
		#expect(try await bosView() == .times([SharedPoop(date: time)], last: time))
		try await a.friends.setLevel(.details, for: bosEntry)
		#expect(try await bosView() == .times([SharedPoop(date: time, details: poop(at: time).poop)], last: time))
		try await a.friends.setLevel(.yesNo, for: bosEntry)
		#expect(try await bosView() == .yesNo(poopedToday: true))
		try await a.friends.setLevel(.off, for: bosEntry)
		#expect(try await bosView() == .nothing)
		try await a.friends.setLevel(.times, for: bosEntry)

		try await a.account.setSharingPaused(true)
		#expect(a.account.profile?.isSharingPaused == true)
		#expect(try await bosView() == .nothing)
		try await a.account.setSharingPaused(false)
		#expect(try await bosView() == .times([SharedPoop(date: time)], last: time))

		// Bo's login gives no other way to Alex's log.
		await #expect(throws: ServerError.signedOut) { try await b.server.entries(of: a.owner, after: nil) }
		let direct = try await b.server.client.from("entries").select().execute()
		#expect(String(decoding: direct.data, as: UTF8.self) == "[]")

		try await b.friends.report(added, reason: "Rude name")
		#expect(try await stack.sql("select reported_id || ' ' || reason from reports where reporter_id = '\(b.owner)'")
			== "\(a.owner.uuidString.lowercased()) Rude name")

		try await a.friends.block(bosEntry)
		#expect(try await bosView() == nil)
		#expect(try await a.friends.blockedPeople().map(\.name) == [bo.name])
		let second = try inviteCode(in: try await b.friends.createInvite())
		await #expect(throws: ServerError.refused) { try await a.friends.accept(code: second) }
	}

	// MARK: Delete the account

	enum AppleStep: CaseIterable { case noCode, fails, works }

	@Test(arguments: AppleStep.allCases)
	func `deleting an account leaves nothing on the server`(apple: AppleStep) async throws {
		let (a, b) = try (stack.phone(), stack.phone())
		try await stack.signIn(a, as: alex)
		try await stack.signIn(b, as: bo)
		// Something in every table that can hold a person.
		let (kept, removed) = (poop(at: now), poop(at: earlier))
		try a.store.save(kept)
		try a.store.save(removed)
		await a.sync()
		try a.store.delete(id: removed.id)
		await a.sync()
		let link = try await a.friends.createInvite()
		let code = try inviteCode(in: link)
		let friend = try #require(try await b.friends.accept(code: code))
		_ = try await a.friends.createInvite()
		try await b.friends.report(friend, reason: "Rude name")
		try await a.server.report(b.owner, reason: "Rude name", owner: a.owner)
		try await b.friends.block(friend)
		try await a.server.registerPushToken(alex.device, isSandbox: true, owner: a.owner)
		try a.expireLogin()
		await a.sync()

		let owner = a.owner
		let traces = [owner.uuidString, kept.id.uuidString, removed.id.uuidString, alex.name, alex.email, alex.appleID, alex.device]
		let before = try await stack.tables(with: traces)
		for table in ["auth.users", "auth.identities", "auth.sessions", "auth.audit_log_entries", "public.profiles", "public.reports", "public.push_tokens"] {
			#expect(before.contains(table))
		}
		let oldLogin = try stack.phone(login: a.login.copy())

		try await stack.appleBehaves(works: apple != .fails)
		let code2 = apple == .noCode ? nil : "code-\(UUID())"
		#expect(try await a.account.deleteAccount(appleCode: code2) == (apple == .works))
		#expect(a.account.phase == .signedOut)
		#expect(a.store.entries == [kept])
		#expect(try await stack.tables(with: traces) == [])

		let calls = try await stack.appleCalls()
		switch apple {
		case .noCode: #expect(calls.isEmpty)
		case .fails: #expect(calls.map(\.path) == ["/auth/token"])
		case .works:
			#expect(calls.map(\.path) == ["/auth/token", "/auth/revoke"])
			#expect(calls.last?.form?["token"] == "refresh-for-\(code2!)")
		}

		// The old login token has not expired yet.
		#expect(oldLogin.server.signedInUser == owner)
		#expect(try await oldLogin.server.profile(of: owner) == nil)
		#expect(try await oldLogin.server.entries(of: owner, after: nil).isEmpty)
		await #expect(throws: ServerError.refused) {
			try await oldLogin.server.saveProfile(of: owner, name: "Back", timeZone: "UTC")
		}
		await #expect(throws: ServerError.refused) { try await oldLogin.server.upload(kept, owner: owner) }
		await #expect(throws: ServerError.signedOut) { try await oldLogin.server.deleteAccount(owner, appleCode: nil) }
		try oldLogin.expireLogin()
		await #expect(throws: ServerError.signedOut) { try await oldLogin.server.profile(of: owner) }
		#expect(try await stack.tables(with: traces) == [])

		// The same person can start again, with a new account.
		try await a.account.signIn(with: stack.login(alex))
		#expect(a.account.question == .name(suggestion: alex.name))
		#expect(a.server.signedInUser != owner)
	}

	@Test func `an account is deleted even if its login history cannot be`() async throws {
		let phone = try stack.phone()
		try await stack.signIn(phone, as: alex)
		let owner = phone.owner
		_ = try await stack.sql("""
			create function private.refuse() returns trigger language plpgsql as $$ begin raise 'refused'; end $$;
			create trigger refuse before delete on auth.audit_log_entries for each row execute function private.refuse();
			""")
		let result = await Result { try await phone.account.deleteAccount(appleCode: nil) }
		let left = try await stack.tables(with: [owner.uuidString, alex.email, alex.name])
		_ = try await stack.sql("drop function private.refuse() cascade")

		#expect(throws: Never.self) { try result.get() }
		#expect(left == ["auth.audit_log_entries"])
		let logs = try await stack.databaseLogs()
		#expect(logs.contains("login history of a deleted account was not removed"))
		#expect(!logs.contains(alex.email))
	}

	// MARK: Notifications

	@Test func `a friend gets one private notification, and the function logs hold nothing personal`() async throws {
		let (a, b) = try (stack.phone(), stack.phone())
		try await stack.signIn(a, as: alex)
		try await stack.signIn(b, as: bo)
		let code = try inviteCode(in: try await a.friends.createInvite())
		_ = try await b.friends.accept(code: code)
		try await b.server.registerPushToken(bo.device, isSandbox: true, owner: b.owner)

		try await stack.appleBehaves()
		var entry = poop(at: now, color: .black)
		entry.symptoms = [.visibleBlood]
		try a.store.save(entry)
		await a.sync()
		let call = try #require(try await stack.appleCalls().first)
		#expect(call.host == "api.sandbox.push.apple.com")
		#expect(call.path == "/3/device/\(bo.device)")
		#expect(call.topic == Bundle.main.bundleIdentifier)
		#expect(call.body == .init(aps: .init(alert: .init(body: "You have an update from \(alex.name)"), sound: "default")))
		#expect(call.claims != nil, "The signature must be valid")

		// An edit is not news.
		entry.symptoms = []
		try a.store.save(entry)
		await a.sync()
		#expect(try await stack.appleCalls().count == 1)

		// Apple has a problem. The log is safe and the phone stays registered.
		func logAgain() async throws {
			_ = try await stack.sql("delete from private.last_pushes where owner_id = '\(a.owner)'")
			try a.store.save(poop(at: now, color: .black))
			await a.sync()
			#expect(a.account.waitingCount == 0)
		}
		let registered = "select count(*) from push_tokens where token = '\(bo.device)'"
		try await stack.appleBehaves(pushAnswer: 503)
		try await logAgain()
		#expect(try await stack.appleCalls().count == 1)
		#expect(try await stack.sql(registered) == "1")
		// Apple says that the app is gone from the phone.
		try await stack.appleBehaves(pushAnswer: 410)
		try await logAgain()
		#expect(try await stack.sql(registered) == "0")

		let logs = try await stack.functionLogs()
		#expect(logs.contains("APNs refused a push: 503"))
		let personal = [alex.name, bo.name, alex.email, a.owner.uuidString, b.owner.uuidString, entry.id.uuidString, bo.device]
		let health = ["black", "brown", "smooth", "medium", "shape", "color", "symptom", "blood", "occurred_at"]
		for text in personal + health {
			#expect(!logs.localizedCaseInsensitiveContains(text), "The logs contain \(text)")
		}
	}
}

// MARK: Helpers

/// New in every test, so a search for one person cannot find another.
private struct Person {
	let name: String
	let appleID = UUID().uuidString.lowercased()
	/// The address of this person's phone at Apple.
	let device = String((0..<64).map { _ in "0123456789abcdef".randomElement()! })
	var email: String { "\(appleID)@privaterelay.example" }

	init(_ name: String) { self.name = "\(name) \(UUID().uuidString.prefix(8))" }
}

private extension Result where Failure == any Error {
	init(_ call: () async throws -> Success) async {
		do { self = .success(try await call()) } catch { self = .failure(error) }
	}
}

/// An entry as the server stores it, so that two phones compare to the millisecond.
private struct Row: Hashable {
	let id: UUID
	let time: String
	let day: String
	let kind: LogEntry.Kind
	let symptoms: Set<Symptom>

	init(_ entry: LogEntry) {
		(id, kind, symptoms) = (entry.id, entry.kind, entry.symptoms)
		(time, day) = (ServerEntry.text(entry.occurredAt), entry.localDay.text)
	}
}

/// One iPhone, with its own log and login.
private struct Phone {
	let store: EntryStore
	let defaults: UserDefaults
	let login: SavedLogin
	let server: SupabaseServer
	let account: Account
	let friends: Friends

	var owner: UUID { store.owner! }
	var log: Set<Row> { Set(store.entries.map(Row.init)) }

	func sync() async {
		account.sync()
		await account.waitForSync()
	}

	func backup() async throws -> Set<LogEntry> {
		var entries: Set<LogEntry> = []
		var last: UUID?
		while case let page = try await server.entries(of: owner, after: last), !page.isEmpty {
			for row in page { entries.insert(try #require(row.entry)) }
			last = page.last?.id
		}
		return entries
	}

	/// The server would refuse this login token, so any call that works after this has a new one.
	func expireLogin() throws {
		var session = try #require(server.client.auth.currentSession)
		session.accessToken = "expired"
		session.expiresAt = Date.now.timeIntervalSince1970 - 60
		login.replaceSession(try JSONEncoder().encode(session))
	}
}

private nonisolated final class SavedLogin: AuthLocalStorage {
	private let values: Mutex<[String: Data]>

	init(_ values: [String: Data] = [:]) { self.values = Mutex(values) }

	func copy() -> SavedLogin { SavedLogin(values.withLock { $0 }) }
	func replaceSession(_ data: Data) {
		values.withLock { values in
			for key in values.keys where key.hasSuffix("-auth-token") { values[key] = data }
		}
	}

	func store(key: String, value: Data) { values.withLock { $0[key] = value } }
	func retrieve(key: String) -> Data? { values.withLock { $0[key] } }
	func remove(key: String) { values.withLock { $0[key] = nil } }
}

/// Talks to `local-stack.mjs` and its fake Apple.
private struct LocalStack {
	struct Failure: Error { let message: String }

	struct AppleCall: Decodable {
		struct Message: Decodable, Equatable {
			struct APS: Decodable, Equatable {
				struct Alert: Decodable, Equatable { let body: String }
				let alert: Alert
				let sound: String
			}
			let aps: APS
		}
		struct Claims: Decodable { let iss: String }

		let host: String
		let path: String
		let form: [String: String]?
		let topic: String?
		let body: Message?
		/// Nil if the signature was wrong.
		let claims: Claims?
	}

	private func setting(_ name: String) throws -> String { try #require(settings["LOCAL_STACK_\(name)"]) }

	private func ask(_ server: String, _ path: String, _ body: String? = nil) async throws -> Data {
		var request = URLRequest(url: try #require(URL(string: try setting(server) + path)))
		request.httpMethod = body == nil ? "GET" : "POST"
		request.httpBody = body.map { Data($0.utf8) }
		let (data, response) = try await URLSession.shared.data(for: request)
		guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure(message: String(decoding: data, as: UTF8.self)) }
		return data
	}

	private func text(_ path: String, _ body: String? = nil) async throws -> String {
		String(decoding: try await ask("CONTROL", path, body), as: UTF8.self)
	}

	private func json(_ value: some Encodable) throws -> String { String(decoding: try JSONEncoder().encode(value), as: UTF8.self) }

	func phone(
		login: SavedLogin = SavedLogin(), store: EntryStore? = nil, defaults: UserDefaults = UserDefaults(suiteName: UUID().uuidString)!
	) throws -> Phone {
		let store = try store ?? .inMemory()
		let url = try #require(URL(string: try setting("URL")))
		let server = SupabaseServer(url: url, key: try setting("KEY"), loginStorage: login)
		let account = Account(store: store, server: server, defaults: defaults)
		let names = BlockedNames(folder: .temporaryDirectory.appending(path: UUID().uuidString))
		let friends = Friends(account: account, server: server, links: InviteLinks(domain: nil), names: names)
		return Phone(store: store, defaults: defaults, login: login, server: server, account: account, friends: friends)
	}

	/// What Apple's sheet or Google's token server gives the app. The app makes the nonce, and they sign its hash.
	func token(_ person: Person, from kind: LoginKind) async throws -> TokenLogin {
		let nonce = Nonce()
		let request = [
			"sub": person.appleID, "email": person.email, "nonce": nonce.hash,
			"name": person.name, "provider": kind.rawValue,
			"audience": try #require(Bundle.main.bundleIdentifier),
		]
		let answer = try JSONDecoder().decode([String: String].self, from: await ask("APPLE", "/login", json(request)))
		return TokenLogin(idToken: try #require(answer["idToken"]), nonce: nonce.value, name: person.name, accessToken: answer["accessToken"])
	}

	func login(_ person: Person, from kind: LoginKind = .apple) async throws -> Login {
		let token = try await token(person, from: kind)
		return kind == .google ? .google(token) : .apple(token)
	}

	/// Makes an account with an email and password, as a person does.
	func signUp(_ phone: Phone, as person: Person, password: String) async throws {
		try await phone.account.signUp(email: person.email, password: password)
		let code = try await code(for: person)
		try await phone.account.signIn(with: .email(person.email, .code(code, newPassword: password, .newAccount)))
		try await phone.account.answerName(person.name)
		await phone.account.waitForSync()
		try #require(phone.account.phase == .signedIn)
	}

	/// The HTML of each email, the oldest first.
	func emails(for person: Person) async throws -> [String] {
		try JSONDecoder().decode([String].self, from: Data(try await text("/emails", person.email).utf8))
	}

	/// The code in the first, second, or later email.
	func code(for person: Person, email number: Int = 1) async throws -> String {
		for _ in 0..<50 {
			let emails = try await emails(for: person)
			if emails.count >= number {
				let html = emails[number - 1]
				#expect(!html.contains("href") && !html.contains("http"), "An email must have no link")
				return String(try #require(html.firstMatch(of: />([0-9]{6})</)).1)
			}
			try await Task.sleep(for: .milliseconds(200))
		}
		throw Failure(message: "No email came")
	}

	/// The server sends one email each minute at most.
	func letAMinutePass(for person: Person) async throws {
		_ = try await sql("""
			update auth.users set confirmation_sent_at = confirmation_sent_at - interval '1 minute',
				recovery_sent_at = recovery_sent_at - interval '1 minute' where email = '\(person.email)'
			""")
	}

	func signIn(_ phone: Phone, as person: Person) async throws {
		try await phone.account.signIn(with: login(person))
		if case .name(let suggestion) = phone.account.question { try await phone.account.answerName(suggestion) }
		await phone.account.waitForSync()
		try #require(phone.account.phase == .signedIn)
	}

	func appleBehaves(works: Bool = true, pushAnswer: Int = 200) async throws {
		_ = try await ask("APPLE", "/behave", #"{"appleWorks": \#(works), "pushAnswer": \#(pushAnswer)}"#)
	}

	/// Since the last `appleBehaves`.
	func appleCalls() async throws -> [AppleCall] {
		try JSONDecoder().decode([AppleCall].self, from: await ask("APPLE", "/calls"))
	}

	func sql(_ query: String) async throws -> String { try await text("/sql", query) }
	func functionLogs() async throws -> String { try await text("/function-logs") }
	func databaseLogs() async throws -> String { try await text("/database-logs") }

	/// Every table in the database, the login service included, that holds one of these texts.
	func tables(with texts: [String]) async throws -> [String] {
		try await text("/tables-with", json(texts)).split(separator: "\n").map(String.init)
	}

	/// Since the last `loseAnswer`.
	func uploads() async throws -> Int { try #require(Int(await text("/uploads"))) }
	func loseAnswer(ofUpload number: Int) async throws { _ = try await text("/lose-answer", "\(number)") }
	func restoreConnection() async throws { _ = try await text("/restore", "") }
}
