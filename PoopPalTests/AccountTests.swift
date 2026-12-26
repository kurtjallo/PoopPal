import Foundation
import Testing
@testable import PoopPal

struct AccountTests {
	private let server = FakeServer()
	private let defaults = UserDefaults(suiteName: UUID().uuidString)!
	private let alex = Login.apple(TokenLogin(idToken: "alex", nonce: "n", name: "Alex"))
	private let bo = Login.apple(TokenLogin(idToken: "bo", nonce: "n", name: "Bo"))
	private let earlier = Date(timeIntervalSince1970: 1_798_804_800)

	private func poop(id: UUID = UUID(), at date: Date? = nil, color: StoolColor = .brown) -> LogEntry {
		LogEntry(id: id, kind: .poop(Poop(shape: .smoothSnake, size: .medium, color: color)), occurredAt: date ?? earlier)
	}

	private func phone(_ entries: LogEntry...) throws -> Account {
		let store = try EntryStore.inMemory()
		for entry in entries { try store.save(entry) }
		return Account(store: store, server: server, defaults: defaults)
	}

	/// Signs in, answers the name question if there is one, and waits for the first backup.
	private func signIn(_ account: Account, as login: Login) async throws {
		try await account.signIn(with: login)
		if case .name(let suggestion) = account.question { try await account.answerName(suggestion) }
		await account.waitForSync()
	}

	private func backup(of login: Login) throws -> [UUID: LogEntry] {
		guard case .apple(let token) = login else { return [:] }
		let user = try #require(server.users[token.idToken])
		return try #require(server.people[user]).entries
	}

	private func sync(_ account: Account, downloading: Bool = false) async {
		account.sync(downloading: downloading)
		await account.waitForSync()
	}

	private func isDone(_ account: Account) -> Bool {
		if case .done = account.backup { true } else { false }
	}

	// MARK: Consent and sign-in

	@Test func `nothing is uploaded without an account`() async throws {
		let account = try phone(poop())
		await account.appOpened()
		await sync(account, downloading: true)
		#expect(server.uploads.isEmpty)
		#expect(account.phase == .signedOut)
	}

	@Test func `a new account asks for the name first, and only then uploads the whole log`() async throws {
		let (first, second) = (poop(), LogEntry(kind: .checkIn, occurredAt: earlier, symptoms: [.fever]))
		let account = try phone(first, second)
		try await account.signIn(with: alex)
		#expect(account.question == .name(suggestion: "Alex"))
		#expect(server.uploads.isEmpty)

		try await account.answerName("Al")
		await account.waitForSync()
		#expect(account.phase == .signedIn)
		#expect(account.profile == Profile(name: "Al", timeZone: TimeZone.current.identifier))
		#expect(try backup(of: alex) == [first.id: first, second.id: second])
		#expect(account.waitingCount == 0)
		#expect(isDone(account))
	}

	@Test func `stopping at the name question leaves you signed out`() async throws {
		let account = try phone(poop())
		try await account.signIn(with: alex)
		await account.cancelSignIn()
		await account.appOpened()
		#expect(account.phase == .signedOut)
		#expect(account.question == nil)
		#expect(server.signedInUser == nil)
		#expect(account.store.owner == nil)
		#expect(server.uploads.isEmpty)
	}

	@Test func `a failed name can be tried again`() async throws {
		let account = try phone(poop())
		try await account.signIn(with: alex)
		server.failure = .noConnection
		await #expect(throws: ServerError.noConnection) { try await account.answerName("Alex") }
		#expect(account.question == .name(suggestion: "Alex"))
		server.failure = nil
		try await account.answerName("Alex")
		#expect(account.phase == .signedIn)
	}

	@Test func `a login that has no consent on this phone is dropped`() async throws {
		// iOS keeps the login when the app is deleted and installed again.
		server.signedInUser = UUID()
		let account = try phone(poop())
		#expect(account.phase == .signedOut)
		await account.appOpened()
		#expect(server.signedInUser == nil)
		#expect(server.uploads.isEmpty)
	}

	// MARK: Restore

	@Test func `logs come back on a second phone, page by page, and nothing waits for upload`() async throws {
		let first = try phone(poop(), poop(at: earlier + 1), poop(at: earlier + 2), poop(at: earlier + 3), poop(at: earlier + 4))
		try await signIn(first, as: alex)
		let uploads = server.uploads.count

		let second = try phone()
		try await second.signIn(with: alex)
		#expect(second.question == nil)
		await second.waitForSync()
		#expect(second.store.entries == first.store.entries)
		#expect(second.waitingCount == 0)
		#expect(server.uploads.count == uploads)
	}

	@Test func `a restore keeps the logs that were already on the phone`() async throws {
		let first = try phone(poop())
		try await signIn(first, as: alex)
		let second = try phone(poop(at: earlier + 60))
		try await signIn(second, as: alex)
		#expect(second.store.entries.count == 2)
		#expect(try backup(of: alex).count == 2)
	}

	@Test func `an entry deleted on another phone goes away, even if it was edited here`() async throws {
		let (kept, removed) = (poop(), poop(at: earlier + 1))
		let first = try phone(kept, removed)
		try await signIn(first, as: alex)
		let second = try phone()
		try await signIn(second, as: alex)

		try first.store.delete(id: removed.id)
		await sync(first)
		try second.store.save(poop(id: removed.id, color: .green))
		await sync(second, downloading: true)
		#expect(second.store.entries == [kept])
		#expect(second.waitingCount == 0)
		#expect(try backup(of: alex) == [kept.id: kept])
	}

	@Test func `an edit made during a download is not overwritten`() async throws {
		let entry = poop()
		let account = try phone(entry)
		try await signIn(account, as: alex)
		let edited = poop(id: entry.id, color: .green)
		let logged = poop(at: earlier + 9)
		server.beforeDownload = { [server] in
			server.beforeDownload = nil
			try account.store.save(edited)
			try account.store.save(logged)
			account.sync()
		}
		await sync(account, downloading: true)
		#expect(account.store.entries == [logged, edited])
		#expect(try backup(of: alex) == [edited.id: edited, logged.id: logged])
	}

	// MARK: Failures

	@Test func `with no network the log keeps working and the upload happens later`() async throws {
		let account = try phone()
		try await signIn(account, as: alex)
		server.failure = .noConnection
		let entry = poop()
		try account.store.save(entry)
		await sync(account)
		#expect(account.backup == .waitingForConnection)
		#expect(account.waitingCount == 1)
		#expect(account.store.entries == [entry])
		#expect(account.phase == .signedIn)

		server.failure = nil
		await account.appOpened()
		await account.waitForSync()
		#expect(try backup(of: alex) == [entry.id: entry])
		#expect(isDone(account))
	}

	@Test func `an expired login pauses the backup, and signing in again continues it`() async throws {
		let account = try phone()
		try await signIn(account, as: alex)
		server.signedInUser = nil
		let entry = poop()
		try account.store.save(entry)
		await sync(account)
		#expect(account.phase == .signedOut)
		#expect(account.isBackupPaused)
		#expect(account.store.entries == [entry])

		try await signIn(account, as: alex)
		#expect(try backup(of: alex) == [entry.id: entry])
	}

	@Test func `an edit made during its own upload is uploaded too`() async throws {
		let account = try phone()
		try await signIn(account, as: alex)
		let entry = poop()
		let edited = poop(id: entry.id, color: .green)
		try account.store.save(entry)
		server.beforeUpload = { [server] in
			server.beforeUpload = nil
			try account.store.save(edited)
		}
		await sync(account)
		#expect(try backup(of: alex) == [edited.id: edited])
		#expect(account.waitingCount == 0)
	}

	@Test func `a lost answer leads to a repeated upload and no duplicate`() async throws {
		let account = try phone()
		try await signIn(account, as: alex)
		let entry = poop()
		try account.store.save(entry)
		server.losesAnswers = true
		await sync(account)
		#expect(account.waitingCount == 1)
		server.losesAnswers = false
		await sync(account)
		#expect(server.uploads.count == 2)
		#expect(try backup(of: alex) == [entry.id: entry])
		#expect(account.waitingCount == 0)
	}

	@Test func `an app that closed halfway finishes the upload the next time`() async throws {
		let folder = URL.temporaryDirectory.appending(path: "AccountTests-\(UUID().uuidString)")
		defer { try? FileManager.default.removeItem(at: folder) }
		let entries = [poop(at: earlier + 2), poop(at: earlier + 1), poop()]
		do {
			let store = try EntryStore(folder: folder)
			for entry in entries { try store.save(entry) }
			let account = Account(store: store, server: server)
			var uploads = 0
			server.beforeUpload = {
				uploads += 1
				if uploads == 2 { throw ServerError.unavailable }
			}
			try await signIn(account, as: alex)
			#expect(account.backup == .failed)
			#expect(account.waitingCount == 2)
		}
		server.beforeUpload = nil
		let account = Account(store: try EntryStore(folder: folder), server: server)
		#expect(account.phase == .signedIn)
		await account.appOpened()
		await account.waitForSync()
		#expect(try backup(of: alex).count == 3)
		#expect(account.store.entries == entries)
		#expect(account.waitingCount == 0)
	}

	@Test func `one refused log does not stop the others`() async throws {
		let (bad, good) = (poop(), poop(at: earlier + 1))
		server.refusedEntries = [bad.id]
		let account = try phone(bad, good)
		try await signIn(account, as: alex)
		#expect(try backup(of: alex) == [good.id: good])
		#expect(account.backup == .failed)
		#expect(account.waitingCount == 1)
		#expect(account.store.entries == [good, bad])
	}

	@Test func `friends hear about a new poop, but not about old ones or check-ins`() async throws {
		let account = try phone(poop(at: .now - 7200), LogEntry(kind: .checkIn, occurredAt: .now))
		try await signIn(account, as: alex)
		#expect(server.notifications == 0)
		try account.store.save(poop(at: .now))
		await sync(account)
		#expect(server.notifications == 1)
	}

	@Test func `the time zone follows the phone`() async throws {
		let account = try phone()
		try await signIn(account, as: alex)
		let user = try #require(server.signedInUser)
		server.people[user]?.profile?.timeZone = "Pacific/Kiritimati"
		await account.appOpened()
		await account.waitForSync()
		#expect(server.people[user]?.profile?.timeZone == TimeZone.current.identifier)
	}

	// MARK: Changing the name

	@Test(arguments: [ServerError.nameNotAllowed, .noConnection, .signedOut, .unavailable])
	func `a new name shows only after the server saved it`(failure: ServerError) async throws {
		let account = try phone()
		try await signIn(account, as: alex)
		let user = try #require(server.signedInUser)
		server.failure = failure
		await #expect(throws: failure) { try await account.changeName("Sam") }
		#expect(account.profile?.name == "Alex")

		server.failure = nil
		try await account.changeName("Sam")
		#expect(account.profile?.name == "Sam")
		#expect(server.people[user]?.profile?.name == "Sam")
	}

	@Test func `a new name does not jump back when an older answer arrives`() async throws {
		let account = try phone()
		try await signIn(account, as: alex)
		server.beforeProfileArrives = { [server] in
			server.beforeProfileArrives = nil
			try await account.changeName("Sam")
		}
		await sync(account)
		#expect(account.profile?.name == "Sam")
	}

	@Test func `a new name shows after the next backup if only the answer got lost`() async throws {
		let account = try phone()
		try await signIn(account, as: alex)
		server.losesAnswers = true
		await #expect(throws: ServerError.noConnection) { try await account.changeName("Sam") }
		#expect(account.profile?.name == "Alex")
		server.losesAnswers = false
		await sync(account)
		#expect(account.profile?.name == "Sam")
	}

	@Test func `nobody can change a name while signed out`() async throws {
		let account = try phone()
		await #expect(throws: ServerError.signedOut) { try await account.changeName("Sam") }
	}

	// MARK: Changing accounts

	@Test func `someone else's account never receives this log`() async throws {
		let entry = poop()
		let account = try phone(entry)
		try await signIn(account, as: alex)
		try await account.signOut(erasingLog: false)
		#expect(account.store.entries == [entry])
		let whileSignedOut = poop(at: earlier + 5)
		try account.store.save(whileSignedOut)
		await sync(account)

		try await account.signIn(with: bo)
		#expect(account.question == .replaceLog)
		await account.appOpened()
		await account.cancelSignIn()
		#expect(try backup(of: bo).isEmpty)
		#expect(account.store.entries == [whileSignedOut, entry])

		try await signIn(account, as: alex)
		#expect(try backup(of: alex).count == 2)
	}

	@Test func `replacing the log removes it from the phone before the other person's log arrives`() async throws {
		let bosEntry = poop(at: earlier + 7)
		try await signIn(try phone(bosEntry), as: bo)
		let alexsEntry = poop()
		let account = try phone(alexsEntry)
		try await signIn(account, as: alex)
		try await account.signOut(erasingLog: false)

		try await account.signIn(with: bo)
		try account.answerReplaceLog()
		await account.waitForSync()
		#expect(account.store.entries == [bosEntry])
		#expect(try backup(of: bo) == [bosEntry.id: bosEntry])
		#expect(try backup(of: alex) == [alexsEntry.id: alexsEntry])
	}

	@Test func `the log stays until the new person finishes signing up`() async throws {
		let entry = poop()
		let account = try phone(entry)
		try await signIn(account, as: alex)
		try await account.signOut(erasingLog: false)
		try await account.signIn(with: bo)
		try account.answerReplaceLog()
		#expect(account.question == .name(suggestion: "Bo"))
		await account.cancelSignIn()
		#expect(account.store.entries == [entry])
	}

	@Test func `signing out can delete the log here, and the backup stays`() async throws {
		let entry = poop()
		let account = try phone(entry)
		try await signIn(account, as: alex)
		try await account.signOut(erasingLog: true)
		#expect(account.store.entries.isEmpty)
		#expect(account.waitingCount == 0)
		#expect(try backup(of: alex) == [entry.id: entry])

		try await signIn(account, as: bo)
		#expect(account.store.entries.isEmpty)
	}

	@Test func `signing out during an upload stops it`() async throws {
		let account = try phone()
		try await signIn(account, as: alex)
		for offset in 0..<3 { try account.store.save(poop(at: earlier + Double(offset))) }
		let (started, start) = AsyncStream.makeStream(of: Void.self)
		server.beforeUpload = {
			start.yield()
			try? await Task.sleep(for: .milliseconds(20))
		}
		account.sync()
		for await _ in started { break }
		try await account.signOut(erasingLog: false)
		let count = server.uploads.count
		#expect(count == 1)
		try await Task.sleep(for: .milliseconds(60))
		#expect(server.uploads.count == count)
		#expect(account.waitingCount == 2)
	}

	// MARK: Deleting the account

	@Test(arguments: ["code", nil])
	func `deleting the account keeps the log here, and it can join a new account`(code: String?) async throws {
		let entry = poop()
		let account = try phone(entry)
		try await signIn(account, as: alex)
		let user = try #require(server.signedInUser)
		#expect(try await account.deleteAccount(appleCode: code) == (code != nil))
		#expect(server.appleCodes == [code])
		#expect(server.people[user] == nil)
		#expect(server.signedInUser == nil)
		#expect(account.phase == .signedOut)
		#expect(!account.isBackupPaused)
		#expect(account.store.entries == [entry])

		try await signIn(account, as: bo)
		#expect(try backup(of: bo) == [entry.id: entry])
	}

	@Test func `before a deletion the whole log comes to this phone, or the app says that it may be incomplete`() async throws {
		let old = try phone(poop(), poop(), poop())
		try await signIn(old, as: alex)

		let new = try phone()
		server.beforeDownload = { throw ServerError.noConnection }
		try await signIn(new, as: alex)
		#expect(await new.downloadWholeLog() == false)

		server.beforeDownload = nil
		#expect(await new.downloadWholeLog())
		#expect(new.store.entries == old.store.entries)

		_ = try await new.deleteAccount(appleCode: "code")
		#expect(new.store.entries.count == 3)
	}

	@Test func `before a deletion the app says if it cannot read a log from a newer version`() async throws {
		let (readable, unreadable) = (poop(), poop())
		try await signIn(try phone(readable, unreadable), as: alex)

		let old = try phone()
		server.unreadableEntries = [unreadable.id]
		try await signIn(old, as: alex)
		#expect(await old.downloadWholeLog() == false)
		#expect(old.store.entries == [readable])

		// Another phone deletes it during the download, so nothing is missing here.
		let user = try #require(server.signedInUser)
		server.people[user]?.deleted.insert(unreadable.id)
		#expect(await old.downloadWholeLog())
	}

	@Test func `a failed deletion changes nothing`() async throws {
		let entry = poop()
		let account = try phone(entry)
		try await signIn(account, as: alex)
		server.failure = .unavailable
		await #expect(throws: ServerError.unavailable) { try await account.deleteAccount(appleCode: "code") }
		#expect(account.phase == .signedIn)
		#expect(account.store.entries == [entry])
		#expect(account.store.owner != nil)
		#expect(try backup(of: alex).count == 1)
	}

	@Test func `a deletion counts as done if only the answer got lost`() async throws {
		let account = try phone(poop())
		try await signIn(account, as: alex)
		let user = try #require(server.signedInUser)
		server.losesAnswers = true
		#expect(try await account.deleteAccount(appleCode: "code") == false)
		#expect(server.people[user] == nil)
		#expect(account.phase == .signedOut)
		#expect(account.store.entries.count == 1)
	}

	/// Asks for a deletion, but the connection breaks before the answer comes.
	private func deleteWithoutAnswer(_ account: Account) async throws {
		server.losesAnswers = true
		server.readFailure = .noConnection
		await #expect(throws: ServerError.noConnection) { try await account.deleteAccount(appleCode: "code") }
		await account.waitForSync()
		#expect(account.phase == .signedIn)
		server.losesAnswers = false
		server.readFailure = nil
	}

	@Test func `a second try after a lost answer finds that the account is already deleted`() async throws {
		let account = try phone(poop())
		try await signIn(account, as: alex)
		try await deleteWithoutAnswer(account)
		await account.appOpened()
		await account.waitForSync()
		#expect(account.accountDisappeared)
		#expect(try await account.deleteAccount(appleCode: "code") == false)
		#expect(account.store.owner == nil)
	}

	@Test func `if the app closes during a deletion, the log can join a new account even after the login ended`() async throws {
		let entry = poop()
		let store = try EntryStore.inMemory()
		try store.save(entry)
		let account = Account(store: store, server: server, defaults: defaults)
		try await signIn(account, as: alex)
		try await deleteWithoutAnswer(account)

		// The server cannot renew the login of a deleted account. The same Apple login then makes a new account.
		server.signedInUser = nil
		server.users = [:]
		let restarted = Account(store: store, server: server, defaults: defaults)
		await restarted.appOpened()
		#expect(restarted.phase == .signedOut)
		try await restarted.signIn(with: alex)
		#expect(restarted.question == .keepLog)
		try restarted.answerKeepLog()
		#expect(restarted.question == .name(suggestion: "Alex"))
		try await restarted.answerName("Alex")
		await restarted.waitForSync()
		#expect(restarted.phase == .signedIn)
		#expect(store.entries == [entry])
		#expect(try backup(of: alex) == [entry.id: entry])
	}

	@Test func `a log never joins someone else's account without a yes, even if a deletion never reached the server`() async throws {
		let entry = poop()
		let account = try phone(entry)
		try await signIn(account, as: alex)
		let alexID = account.store.owner
		server.failure = .noConnection
		await #expect(throws: ServerError.noConnection) { try await account.deleteAccount(appleCode: "code") }
		await account.waitForSync()
		// The login ends before the app reaches the server again.
		server.failure = nil
		server.signedInUser = nil
		await sync(account)
		#expect(account.phase == .signedOut)

		try await account.signIn(with: bo)
		#expect(account.question == .keepLog)
		await account.cancelSignIn()
		#expect(account.store.owner == alexID)
		#expect(account.store.entries == [entry])

		try await account.signIn(with: bo)
		try account.answerReplaceLog()
		try await account.answerName("Bo")
		await account.waitForSync()
		#expect(account.phase == .signedIn)
		#expect(account.store.entries.isEmpty)
		#expect(try backup(of: bo).isEmpty)
		#expect(try backup(of: alex) == [entry.id: entry])
	}

	@Test func `a deletion that did not happen leaves the log with its account`() async throws {
		let account = try phone(poop())
		try await signIn(account, as: alex)
		server.failure = .unavailable
		await #expect(throws: ServerError.unavailable) { try await account.deleteAccount(appleCode: "code") }
		await account.waitForSync()
		server.failure = nil
		await sync(account)

		server.signedInUser = nil
		await sync(account)
		#expect(account.phase == .signedOut)
		try await account.signIn(with: bo)
		#expect(account.question == .replaceLog)
	}

	@Test func `signing out after a deletion without an answer leaves the log with its account`() async throws {
		let account = try phone(poop())
		try await signIn(account, as: alex)
		server.failure = .noConnection
		await #expect(throws: ServerError.noConnection) { try await account.deleteAccount(appleCode: "code") }
		try await account.signOut(erasingLog: false)
		server.failure = nil
		try await account.signIn(with: bo)
		#expect(account.question == .replaceLog)
	}

	@Test func `an account deleted on another phone leaves the log here`() async throws {
		let entry = poop()
		let account = try phone(entry)
		try await signIn(account, as: alex)
		let user = try #require(server.signedInUser)
		server.people[user]?.profile = nil
		await account.appOpened()
		await account.waitForSync()
		#expect(account.phase == .signedOut)
		#expect(account.accountDisappeared)
		#expect(account.store.entries == [entry])
		#expect(account.store.owner == nil)
	}

	@Test func `someone under 18 can get the whole log and delete the account, but uploads nothing`() async throws {
		let old = poop()
		let account = try phone(old)
		try await signIn(account, as: alex)
		let new = poop(at: earlier + 60)
		account.mayUpload = false
		try account.store.save(new)
		#expect(await account.downloadWholeLog())
		#expect(try Array(backup(of: alex).keys) == [old.id])
		_ = try await account.deleteAccount(appleCode: nil)
		#expect(Set(account.store.entries) == [old, new])

		try await signIn(account, as: bo)
		#expect(try backup(of: bo).count == 2)
	}

	@Test func `a sign-in while a deleted account still signs out backs up the log`() async throws {
		let account = try phone(poop())
		try await signIn(account, as: alex)
		server.people[try #require(server.signedInUser)]?.profile = nil
		server.beforeSignOutArrives = { [server] in
			server.beforeSignOutArrives = nil
			try? await account.signIn(with: bo)
			try? await account.answerName("Bo")
		}
		await account.appOpened()
		await account.waitForSync()
		await account.waitForSync()
		#expect(account.phase == .signedIn)
		#expect(try backup(of: bo).count == 1)
	}
}
