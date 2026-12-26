import Foundation
import Supabase
import Testing
@testable import PoopPal

nonisolated private let settings = ProcessInfo.processInfo.environment

/// Real calls to Postgres and its web API. `supabase/tests/web-api.mjs` starts both and runs this suite.
@Suite(.enabled(if: settings["POOPPAL_URL"] != nil, "Run supabase/tests/web-api.mjs"), .serialized)
struct WebAPITests {
	private let date = Date(timeIntervalSince1970: 1_798_804_800.125)

	/// Each person exists on the server, but has no profile yet.
	private func person(_ number: Int) throws -> (server: SupabaseServer, id: UUID) {
		let id = try #require(UUID(uuidString: "00000000-0000-4000-8000-00000000000\(number)"))
		let token = try #require(settings["POOPPAL_TOKEN_\(number)"])
		let url = try #require(settings["POOPPAL_URL"].flatMap(URL.init))
		return (SupabaseServer(url: url, key: "sb_publishable_test", loginStorage: FixedLogin(user: id, token: token)), id)
	}

	@Test func `profile, upload, edit, repeat, and delete`() async throws {
		let (server, me) = try person(1)
		var entry = LogEntry(
			kind: .poop(Poop(shape: .liquid, size: .large, color: .red, colorCause: .food)),
			occurredAt: date,
			timeZone: try #require(TimeZone(identifier: "Pacific/Kiritimati")),
			symptoms: [.visibleBlood, .straining],
			isOnPeriod: true
		)
		#expect(try await server.profile(of: me) == nil)
		await #expect(throws: ServerError.refused) { try await server.upload(entry, owner: me) }
		await #expect(throws: ServerError.refused) {
			try await server.saveProfile(of: me, name: "Alex", timeZone: "Mars/Olympus")
		}
		try await server.saveProfile(of: me, name: "Alex", timeZone: "UTC")
		try await server.saveProfile(of: me, name: "Al 💩", timeZone: "UTC")
		try await server.saveTimeZone("Asia/Tokyo", of: me)
		#expect(try await server.profile(of: me) == Profile(name: "Al 💩", timeZone: "Asia/Tokyo"))

		try await server.upload(entry, owner: me)
		try await server.upload(entry, owner: me)
		#expect(try await entries(server, me) == [entry])

		entry.kind = .poop(Poop(shape: .mushy, size: .small, color: .brown))
		entry.symptoms = []
		entry.isOnPeriod = false
		try await server.upload(entry, owner: me)
		#expect(try await entries(server, me) == [entry])
		entry.kind = .checkIn
		try await server.upload(entry, owner: me)
		#expect(try await entries(server, me) == [entry])

		try await server.deleteEntry(entry.id, owner: me)
		try await server.deleteEntry(entry.id, owner: me)
		try await server.upload(entry, owner: me)
		#expect(try await server.entries(of: me, after: nil).isEmpty)
		#expect(try await server.deletedEntries(of: me, after: nil) == [entry.id])
	}

	@Test func `one person cannot write to or read from another person's log`() async throws {
		let (alex, alexID) = try person(2)
		let (bo, boID) = try person(3)
		try await alex.saveProfile(of: alexID, name: "Alex", timeZone: "UTC")
		try await bo.saveProfile(of: boID, name: "Bo", timeZone: "UTC")
		let entry = LogEntry(kind: .checkIn, occurredAt: date)
		try await alex.upload(entry, owner: alexID)

		// The app stops this before it sends anything.
		await #expect(throws: ServerError.signedOut) { try await bo.upload(entry, owner: alexID) }
		await #expect(throws: ServerError.signedOut) { try await bo.entries(of: alexID, after: nil) }
		// The server stops it too.
		await #expect(throws: PostgrestError.self) {
			try await bo.client.from("entries").insert(ServerEntry(LogEntry(kind: .checkIn, occurredAt: date), owner: alexID)).execute()
		}
		#expect(try await bo.entries(of: boID, after: nil).isEmpty)
		#expect(try await entries(alex, alexID) == [entry])
	}

	@Test func `a log longer than one page comes back complete on a second phone`() async throws {
		let (server, me) = try person(4)
		try await server.saveProfile(of: me, name: "Alex", timeZone: "UTC")
		let first = try EntryStore.inMemory()
		let logs = (0..<1005).map { LogEntry(kind: .checkIn, occurredAt: date + Double($0) * 60.007) }
		// One request for all, to keep the test short. The other tests cover single uploads.
		try await server.client.from("entries").insert(logs.map { ServerEntry($0, owner: me) }).execute()
		let extra = LogEntry(kind: .poop(Poop(shape: .pebbles, size: .small, color: .pale)), occurredAt: .now)
		try first.save(extra)
		try first.link(to: me)
		let firstPhone = Account(store: first, server: server)
		await firstPhone.appOpened()
		await firstPhone.waitForSync()
		#expect(first.entries.count == 1006)
		#expect(firstPhone.waitingCount == 0)

		let second = try EntryStore.inMemory()
		try second.link(to: me)
		let secondPhone = Account(store: second, server: server)
		await secondPhone.appOpened()
		await secondPhone.waitForSync()
		#expect(second.entries.map(\.id) == first.entries.map(\.id))
		#expect(Set(second.entries.map(\.id)) == Set(logs.map(\.id) + [extra.id]))

		let before = second.entries
		await secondPhone.appOpened()
		await secondPhone.waitForSync()
		#expect(second.entries == before)
	}

	@Test func `two people become friends, share, pause, report, and block`() async throws {
		let (alex, alexID) = try person(5)
		let (bo, boID) = try person(6)
		func bosView() async throws -> Friend { try #require(try await bo.friends(of: boID).first) }

		await #expect(throws: ServerError.signedOut) { try await alex.createInvite(owner: alexID) }
		try await alex.saveProfile(of: alexID, name: "Alex", timeZone: "UTC")
		try await bo.saveProfile(of: boID, name: "Bo", timeZone: "UTC")
		#expect(try await bo.friends(of: boID).isEmpty)

		let code = try await alex.createInvite(owner: alexID)
		let link = try #require(InviteLinks(domain: nil).link(for: code))
		#expect(InviteLinks(domain: nil).open(link) == .code(code))
		await #expect(throws: ServerError.refused) { try await alex.acceptInvite(code, owner: alexID) }
		await #expect(throws: ServerError.refused) { try await bo.acceptInvite("wrong", owner: boID) }
		try await bo.acceptInvite(code, owner: boID)
		await #expect(throws: ServerError.refused) { try await bo.acceptInvite(code, owner: boID) }
		#expect(try await bosView() == Friend(id: alexID, name: "Alex", myLevel: .times, sharing: .times([], last: nil)))

		// A date that this app cannot read would break Bo's whole list, and he could not remove Alex from it.
		for date in ["-infinity", "0001-12-31T00:00:00+00:00 BC"] {
			_ = try? await alex.client.from("entries").insert([
				"id": UUID().uuidString, "kind": "poop", "occurred_at": date, "local_day": "2026-12-31",
				"shape": "4", "size": "medium", "color": "brown",
			]).execute()
			#expect(try await bosView().sharing == .times([], last: nil))
		}

		// Now is always today, also just after midnight.
		let poop = Poop(shape: .smoothSnake, size: .medium, color: .brown)
		let now = Date(timeIntervalSince1970: Date.now.timeIntervalSince1970.rounded(.down) + 0.125)
		try await alex.upload(LogEntry(kind: .poop(poop), occurredAt: now), owner: alexID)
		#expect(try await bosView().sharing == .times([SharedPoop(date: now)], last: now))
		try await alex.setLevel(.details, for: boID, owner: alexID)
		#expect(try await bosView().sharing == .times([SharedPoop(date: now, details: poop)], last: now))
		try await alex.setLevel(.yesNo, for: boID, owner: alexID)
		#expect(try await bosView().sharing == .yesNo(poopedToday: true))
		#expect(try await alex.friends(of: alexID).first?.myLevel == .yesNo)
		try await alex.setLevel(.off, for: boID, owner: alexID)
		#expect(try await bosView().sharing == .nothing)
		try await alex.setLevel(.times, for: boID, owner: alexID)

		await #expect(throws: ServerError.nameNotAllowed) { try await alex.saveName("F.ü-c k", of: alexID) }
		await #expect(throws: ServerError.nameNotAllowed) { try await alex.saveProfile(of: alexID, name: "Sh1t", timeZone: "UTC") }
		#expect(try await bosView().name == "Alex")
		try await alex.saveName("Zoë 💩", of: alexID)
		#expect(try await alex.profile(of: alexID)?.name == "Zoë 💩")
		#expect(try await bosView().name == "Zoë 💩")
		try await alex.saveSharingPaused(true, of: alexID)
		#expect(try await alex.profile(of: alexID)?.isSharingPaused == true)
		#expect(try await bosView().sharing == .nothing)
		try await alex.saveSharingPaused(false, of: alexID)

		for _ in 0..<10 { try await bo.report(alexID, reason: "Rude name", owner: boID) }
		await #expect(throws: ServerError.refused) { try await bo.report(alexID, reason: "Again", owner: boID) }

		let token = String(repeating: "ab", count: 32)
		try await bo.registerPushToken(token, isSandbox: true, owner: boID)
		try await alex.registerPushToken(token, isSandbox: false, owner: alexID)
		await #expect(throws: ServerError.refused) { try await bo.registerPushToken("short", isSandbox: true, owner: boID) }
		try await alex.removePushToken(token, owner: alexID)

		let second = try await bo.createInvite(owner: boID)
		try await alex.block(boID, owner: alexID)
		#expect(try await bo.friends(of: boID).isEmpty)
		#expect(try await alex.blockedPeople(of: alexID) == [boID])
		#expect(try await bo.blockedPeople(of: boID).isEmpty)
		await #expect(throws: ServerError.refused) { try await alex.acceptInvite(second, owner: alexID) }
		await #expect(throws: ServerError.refused) { try await alex.setLevel(.times, for: boID, owner: alexID) }
		try await alex.unblock(boID, owner: alexID)
		#expect(try await alex.blockedPeople(of: alexID).isEmpty)
		try await alex.acceptInvite(second, owner: alexID)
		#expect(try await alex.friends(of: alexID).map(\.name) == ["Bo"])
		try await bo.removeFriend(alexID, owner: boID)
		#expect(try await alex.friends(of: alexID).isEmpty)

		for _ in 0..<10 { _ = try await bo.createInvite(owner: boID) }
		await #expect(throws: ServerError.refused) { try await bo.createInvite(owner: boID) }
	}

	private func entries(_ server: SupabaseServer, _ owner: UUID) async throws -> [LogEntry?] {
		try await server.entries(of: owner, after: nil).map(\.entry)
	}
}

/// A login that is already saved, because no Apple login is possible in a test.
nonisolated struct FixedLogin: AuthLocalStorage {
	let session: Data

	init(user: UUID, token: String) {
		let session = Session(
			accessToken: token, tokenType: "bearer", expiresIn: 3600,
			expiresAt: Date.now.timeIntervalSince1970 + 3600, refreshToken: "none",
			user: User(id: user, appMetadata: [:], userMetadata: [:], aud: "authenticated", createdAt: .now, updatedAt: .now)
		)
		self.session = try! JSONEncoder().encode(session)
	}

	func store(key: String, value: Data) {}
	func retrieve(key: String) -> Data? { key.hasSuffix("-auth-token") ? session : nil }
	func remove(key: String) {}
}
