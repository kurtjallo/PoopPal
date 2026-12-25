import Foundation
import Testing
@testable import PoopPal

struct FriendsTests {
	private let server = FakeServer()
	private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)

	/// A phone with the friends screen. Nobody is signed in.
	private func phone() throws -> Friends {
		let account = Account(store: try .inMemory(), server: server)
		return Friends(account: account, server: server, links: InviteLinks(domain: nil), names: BlockedNames(folder: folder))
	}

	private func signIn(_ friends: Friends, as name: String = "Alex") async throws -> UUID {
		try await friends.account.signIn(with: .apple(TokenLogin(idToken: name, nonce: "n", name: name)))
		if case .replaceLog = friends.account.question { try friends.account.answerReplaceLog() }
		if case .name = friends.account.question { try await friends.account.answerName(name) }
		await friends.account.waitForSync()
		await friends.accountChanged()
		return try #require(friends.owner)
	}

	/// Alex is signed in, and Bo is a friend.
	private func alexAndBo() async throws -> (friends: Friends, alex: UUID, bo: Friend) {
		let friends = try phone()
		let alex = try await signIn(friends)
		let bo = server.addPerson("Bo")
		server.befriend(alex, bo)
		await friends.refresh()
		return (friends, alex, try #require(friends.friend(bo)))
	}

	// MARK: The list

	@Test func `a friend with no logs, and a friend who paused or switched off`() async throws {
		let (friends, alex, bo) = try await alexAndBo()
		#expect(bo.sharing == .times([], last: nil))
		server.people[bo.id]?.profile?.isSharingPaused = true
		await friends.refresh()
		let paused = friends.list
		server.people[bo.id]?.profile?.isSharingPaused = false
		server.levels[bo.id]?[alex] = .off
		await friends.refresh()
		#expect(friends.list == paused)
		#expect(friends.friend(bo.id)?.sharing == .nothing)
	}

	@Test func `the last answer stays while there is no connection`() async throws {
		let (friends, _, _) = try await alexAndBo()
		let (list, date) = (friends.list, friends.loadedAt)
		server.failure = .noConnection
		await friends.refresh()
		#expect(friends.list == list && friends.loadedAt == date)
		#expect(friends.refreshError == .noConnection)
		server.failure = nil
		await friends.refresh()
		#expect(friends.refreshError == nil)
	}

	@Test func `signing out hides friends, and a new person never sees them`() async throws {
		let (friends, _, _) = try await alexAndBo()
		try await friends.account.signOut(erasingLog: true)
		#expect(friends.list == nil)
		await friends.accountChanged()
		server.beforeFriendsArrive = { throw ServerError.noConnection }
		_ = try await signIn(friends, as: "Cy")
		#expect(friends.list == nil)
		#expect(friends.refreshError == .noConnection)
	}

	@Test func `an answer that arrives after the sign-out is dropped`() async throws {
		let (friends, _, _) = try await alexAndBo()
		server.beforeFriendsArrive = { [server] in
			server.beforeFriendsArrive = nil
			try await friends.account.signOut(erasingLog: true)
			_ = try await signIn(friends, as: "Cy")
		}
		await friends.refresh()
		#expect(friends.list == [])
	}

	// MARK: Levels

	@Test func `a new level shows after the server has it`() async throws {
		let (friends, alex, bo) = try await alexAndBo()
		try await friends.setLevel(.off, for: bo)
		#expect(server.levels[alex]?[bo.id] == .off)
		#expect(friends.friend(bo.id)?.myLevel == .off)
	}

	@Test func `a failed level goes back`() async throws {
		let (friends, _, bo) = try await alexAndBo()
		server.failure = .noConnection
		await #expect(throws: ServerError.noConnection) { try await friends.setLevel(.off, for: bo) }
		#expect(friends.friend(bo.id)?.myLevel == .times)
		#expect(friends.levelChanges.isEmpty)
	}

	@Test func `a level that was saved without an answer is not an error`() async throws {
		let (friends, _, bo) = try await alexAndBo()
		server.losesAnswers = true
		try await friends.setLevel(.off, for: bo)
		#expect(friends.friend(bo.id)?.myLevel == .off)
	}

	@Test func `when nobody can say which level is saved, the app shows the one that shares more`() async throws {
		let (friends, _, bo) = try await alexAndBo()
		server.losesAnswers = true
		server.readFailure = .noConnection
		await #expect(throws: ServerError.noConnection) { try await friends.setLevel(.details, for: bo) }
		#expect(friends.friend(bo.id)?.myLevel == .details)
		let now = try #require(friends.friend(bo.id))
		await #expect(throws: ServerError.noConnection) { try await friends.setLevel(.off, for: now) }
		#expect(friends.friend(bo.id)?.myLevel == .details)
	}

	@Test func `a slow refresh does not bring the old level back`() async throws {
		let (friends, _, bo) = try await alexAndBo()
		server.beforeFriendsArrive = { [server] in
			server.beforeFriendsArrive = nil
			try await friends.setLevel(.off, for: bo)
		}
		await friends.refresh()
		#expect(friends.friend(bo.id)?.myLevel == .off)
	}

	// MARK: Pause

	@Test func `pause and resume`() async throws {
		let (friends, alex, _) = try await alexAndBo()
		let account = friends.account
		try await account.setSharingPaused(true)
		#expect(account.profile?.isSharingPaused == true)
		#expect(server.people[alex]?.profile?.isSharingPaused == true)
		try await account.setSharingPaused(false)
		#expect(account.profile?.isSharingPaused == false)
	}

	@Test func `a failed pause goes back to sharing`() async throws {
		let account = try await alexAndBo().friends.account
		server.failure = .noConnection
		await #expect(throws: ServerError.noConnection) { try await account.setSharingPaused(true) }
		#expect(account.profile?.isSharingPaused == false)
		#expect(!account.isChangingPause)
	}

	@Test func `the app never claims a pause that it cannot check`() async throws {
		let account = try await alexAndBo().friends.account
		try await account.setSharingPaused(true)
		// Sharing starts again on the server, but the answer gets lost.
		server.losesAnswers = true
		server.readFailure = .noConnection
		await #expect(throws: ServerError.noConnection) { try await account.setSharingPaused(false) }
		#expect(account.profile?.isSharingPaused == false)
	}

	@Test func `a pause that was saved without an answer is not an error`() async throws {
		let account = try await alexAndBo().friends.account
		server.losesAnswers = true
		try await account.setSharingPaused(true)
		#expect(account.profile?.isSharingPaused == true)
	}

	@Test func `a slow backup does not bring the old pause back`() async throws {
		let account = try await alexAndBo().friends.account
		try await account.setSharingPaused(true)
		server.beforeProfileArrives = { [server] in
			server.beforeProfileArrives = nil
			try await account.setSharingPaused(false)
		}
		account.sync()
		await account.waitForSync()
		#expect(account.profile?.isSharingPaused == false)
	}

	// MARK: Remove, block, and report

	@Test func `removing a friend works for both`() async throws {
		let (friends, alex, bo) = try await alexAndBo()
		try await friends.remove(bo)
		#expect(friends.list == [])
		#expect(server.levels[bo.id]?[alex] == nil)
	}

	@Test func `a failed remove or block keeps the friend`() async throws {
		let (friends, alex, bo) = try await alexAndBo()
		server.failure = .noConnection
		await #expect(throws: ServerError.noConnection) { try await friends.remove(bo) }
		await #expect(throws: ServerError.noConnection) { try await friends.block(bo) }
		#expect(friends.list?.map(\.id) == [bo.id])
		// The name of someone who is not blocked does not stay on the phone.
		#expect(BlockedNames(folder: folder).names(for: alex).isEmpty)
		server.failure = nil
		#expect(try await friends.blockedPeople().isEmpty)
		#expect(BlockedNames(folder: folder).names(for: alex).isEmpty)
	}

	@Test func `a block without an answer still has a name later`() async throws {
		let (friends, _, bo) = try await alexAndBo()
		server.losesAnswers = true
		server.readFailure = .noConnection
		await #expect(throws: ServerError.noConnection) { try await friends.block(bo) }
		server.readFailure = nil
		#expect(try await friends.blockedPeople() == [.init(id: bo.id, name: "Bo")])
	}

	@Test func `a blocked person has a name, and cannot be added again until unblocked`() async throws {
		let (friends, _, bo) = try await alexAndBo()
		try await friends.block(bo)
		#expect(friends.list == [])
		let blocked = try await friends.blockedPeople()
		#expect(blocked == [.init(id: bo.id, name: "Bo")])

		server.invites["code"] = bo.id
		await #expect(throws: ServerError.refused) { try await friends.accept(code: "code") }
		try await friends.unblock(blocked[0])
		#expect(try await friends.blockedPeople().isEmpty)
		#expect(try await friends.accept(code: "code")?.name == "Bo")
	}

	@Test func `the names of blocked people belong to one account`() async throws {
		let (friends, alex, bo) = try await alexAndBo()
		try await friends.block(bo)
		try await friends.account.signOut(erasingLog: false)
		await friends.accountChanged()
		#expect(BlockedNames(folder: folder).names(for: alex) == [bo.id: "Bo"])
		let cy = try await signIn(friends, as: "Cy")
		#expect(BlockedNames(folder: folder).names(for: alex).isEmpty)
		#expect(BlockedNames(folder: folder).names(for: cy).isEmpty)
	}

	@Test func `someone blocked on another phone has no name`() async throws {
		let (friends, alex, bo) = try await alexAndBo()
		server.blocks[alex] = [bo.id]
		#expect(try await friends.blockedPeople() == [.init(id: bo.id, name: nil)])
	}

	@Test func `a report reaches the server and keeps the friend`() async throws {
		let (friends, _, bo) = try await alexAndBo()
		try await friends.report(bo, reason: "Rude name")
		#expect(server.reports.map(\.reason) == ["Rude name"])
		#expect(friends.list?.count == 1)
	}

	// MARK: Invites

	@Test func `the default level after an invite is times`() async throws {
		let alex = try phone()
		let alexID = try await signIn(alex)
		let link = try await alex.createInvite()
		try await alex.account.signOut(erasingLog: true)

		let bo = try phone()
		_ = try await signIn(bo, as: "Bo")
		guard case .code(let code) = bo.links.open(link) else { return #expect(Bool(false), "Not an invite") }
		let friend = try await bo.accept(code: code)
		#expect(friend?.id == alexID && friend?.myLevel == .times)
		await #expect(throws: ServerError.refused) { try await bo.accept(code: code) }
	}

	@Test func `while signed out, an invite is not used, and it works after the sign-in`() async throws {
		let friends = try phone()
		server.invites["code"] = server.addPerson("Bo")
		await #expect(throws: ServerError.signedOut) { try await friends.accept(code: "code") }
		#expect(server.acceptedCodes.isEmpty)
		_ = try await signIn(friends)
		#expect(try await friends.accept(code: "code")?.name == "Bo")
	}

	@Test func `an invite that was accepted without an answer still counts`() async throws {
		let friends = try phone()
		_ = try await signIn(friends)
		server.invites["code"] = server.addPerson("Bo")
		server.losesAnswers = true
		// The connection is gone until the next try.
		server.beforeFriendsArrive = { [server] in if !server.acceptedCodes.isEmpty { throw ServerError.noConnection } }
		await #expect(throws: ServerError.noConnection) { try await friends.accept(code: "code") }
		server.losesAnswers = false
		server.beforeFriendsArrive = nil
		#expect(try await friends.accept(code: "code")?.name == "Bo")
	}

	@Test func `a wrong, used, or own code gives the same answer`() async throws {
		let friends = try phone()
		let alex = try await signIn(friends)
		server.invites["own"] = alex
		await #expect(throws: ServerError.refused) { try await friends.accept(code: "wrong") }
		await #expect(throws: ServerError.refused) { try await friends.accept(code: "own") }
	}

	@Test func `ten open invites are the limit`() async throws {
		let friends = try phone()
		_ = try await signIn(friends)
		for _ in 0..<10 { _ = try await friends.createInvite() }
		await #expect(throws: ServerError.refused) { try await friends.createInvite() }
	}
}
