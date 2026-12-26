import Foundation
import Testing
@testable import PoopPal

extension LocalStackTests {
	/// Whole ways through the app, for each kind of login. `supabase/tests/attacks.mjs` tries to break in.
	@Suite(.serialized) struct Journeys {
		private let stack = LocalStack()
		private let alex = Person("Alex")
		private let password = "password \(UUID().uuidString)"
		private let earlier = Date(timeIntervalSince1970: 1_790_000_000.125)

		private func entry(_ offset: Double = 0) -> LogEntry {
			LogEntry(kind: .poop(Poop(shape: .smoothSnake, size: .medium, color: .brown)), occurredAt: earlier + offset, symptoms: [.fever])
		}

		/// The first sign-in, with the code and the name.
		private func start(_ phone: Phone, with kind: LoginKind) async throws {
			switch kind {
			case .email: try await stack.signUp(phone, as: alex, password: password)
			case .apple, .google:
				try await phone.account.signIn(with: stack.login(alex, from: kind))
				#expect(phone.account.question == .name(suggestion: alex.name))
				try await phone.account.answerName(alex.name)
				await phone.account.waitForSync()
			}
			try #require(phone.account.phase == .signedIn)
		}

		/// Every later sign-in. It must ask nothing.
		private func signIn(_ phone: Phone, with kind: LoginKind) async throws {
			let login = try await kind == .email ? stack.login(alex, password: password) : stack.login(alex, from: kind)
			try await phone.account.signIn(with: login)
			await phone.account.waitForSync()
			try #require(phone.account.phase == .signedIn)
		}

		@Test(arguments: [LoginKind.apple, .google, .email])
		func `a log survives a sign-out and comes back on a second phone, until the account is deleted`(kind: LoginKind) async throws {
			let phone = try stack.phone()
			let first = entry()
			try phone.store.save(first)
			try await start(phone, with: kind)
			let owner = phone.owner
			#expect(try await phone.backup() == [first])

			try await phone.account.signOut(erasingLog: true)
			#expect(phone.server.signedInUser == nil)
			#expect(phone.store.entries.isEmpty)
			#expect(phone.account.lastLogin == kind)
			try await signIn(phone, with: kind)
			#expect(phone.owner == owner)
			#expect(phone.store.entries == [first])

			let second = try stack.phone()
			try await signIn(second, with: kind)
			#expect(second.owner == owner)
			#expect(second.store.entries == [first])
			try second.store.save(entry(60))
			await second.sync()

			let traces = [owner.uuidString, first.id.uuidString, alex.name, alex.email, kind == .google ? alex.googleID : alex.appleID]
			#expect(try await stack.tables(with: traces).count >= 5)
			try await stack.appleBehaves()
			#expect(await second.account.usesApple() == (kind == .apple))
			let code = kind == .apple ? "code-\(UUID())" : nil
			#expect(try await second.account.deleteAccount(appleCode: code) == (kind == .apple))
			#expect(try await stack.appleCalls().count == (kind == .apple ? 2 : 0))
			#expect(try await stack.tables(with: traces) == [])
			#expect(second.store.entries.count == 2)

			// The first phone learns it, and keeps its log.
			await phone.sync()
			#expect(phone.account.phase == .signedOut)
			#expect(phone.store.entries == [first])
			#expect(try await stack.tables(with: traces) == [])
		}

		@Test(arguments: [LoginKind.apple, .google, .email])
		func `an expired login token renews itself, and the app continues`(kind: LoginKind) async throws {
			let phone = try stack.phone()
			try await start(phone, with: kind)
			let old = try #require(phone.server.client.auth.currentSession)
			try phone.expireLogin()
			let new = entry()
			try phone.store.save(new)
			await phone.sync()
			#expect(phone.account.phase == .signedIn)
			#expect(try await phone.backup() == [new])
			let renewed = try #require(phone.server.client.auth.currentSession)
			#expect(renewed.accessToken != old.accessToken && renewed.accessToken != "expired")
			#expect(renewed.refreshToken != old.refreshToken)
			#expect(renewed.user.id == old.user.id)
		}

		@Test func `a new password ends the old one and the logins of other phones`() async throws {
			let (phone, other) = try (stack.phone(), stack.phone())
			try await start(phone, with: .email)
			try await signIn(other, with: .email)
			let kept = entry()
			try other.store.save(kept)
			await other.sync()
			try await phone.account.signOut(erasingLog: false)

			try await phone.account.sendCode(to: alex.email, for: .forgottenPassword, robotToken: stack.robotToken())
			let code = try await stack.code(for: alex, email: 2)
			let new = "new \(password)"
			try await phone.account.signIn(with: .email(alex.email, .code(code, newPassword: new, .forgottenPassword)))
			await phone.account.waitForSync()
			#expect(phone.account.phase == .signedIn)
			#expect(phone.store.entries == [kept])

			// The next time that the other phone needs a new token, it is signed out. It keeps its log.
			try other.expireLogin()
			await other.sync()
			#expect(other.account.phase == .signedOut)
			#expect(other.store.entries == [kept])
			await #expect(throws: ServerError.wrongEmailOrPassword) { try await signIn(other, with: .email) }
			try await other.account.signIn(with: stack.login(alex, password: new))
			#expect(other.account.phase == .signedIn)

			// The phone that changed the password stays signed in.
			try phone.expireLogin()
			await phone.sync()
			#expect(phone.account.phase == .signedIn)
		}

		@Test func `the same confirmed email reaches one account through Google and a password`() async throws {
			let (phone, second) = try (stack.phone(), stack.phone())
			let log = entry()
			try phone.store.save(log)
			try await start(phone, with: .email)
			try await signIn(second, with: .google)
			#expect(second.owner == phone.owner)
			#expect(second.store.entries == [log])
			#expect(await second.server.loginKinds() == [.email, .google])
			try await second.account.signOut(erasingLog: true)
			try await signIn(second, with: .email)
			#expect(second.store.entries == [log])
		}

		@Test func `an unconfirmed email account cannot get into a later Google login`() async throws {
			let (thief, phone) = try (stack.phone(), stack.phone())
			try await thief.account.signUp(email: alex.email, password: password, robotToken: stack.robotToken())
			_ = try await stack.code(for: alex)
			let log = entry()
			try phone.store.save(log)
			try await start(phone, with: .google)

			await #expect(throws: ServerError.wrongEmailOrPassword) {
				try await thief.account.signIn(with: stack.login(alex, password: password))
			}
			#expect(thief.server.signedInUser == nil)
			#expect(await phone.server.loginKinds() == [.google])
			#expect(try await phone.backup() == [log])
		}

		@Test func `a sign-up with the email of a Google account changes nothing there`() async throws {
			let (phone, thief) = try (stack.phone(), stack.phone())
			try await start(phone, with: .google)
			try await thief.account.signUp(email: alex.email, password: password, robotToken: stack.robotToken())
			await #expect(throws: ServerError.wrongEmailOrPassword) {
				try await thief.account.signIn(with: stack.login(alex, password: password))
			}
			#expect(try await stack.emails(for: alex).isEmpty)
			#expect(await phone.server.loginKinds() == [.google])
		}

		@Test func `a login leaves no token, code, or password in the settings of the app`() async throws {
			let phone = try stack.phone()
			try await start(phone, with: .email)
			let session = try #require(phone.server.client.auth.currentSession)
			let saved = "\(phone.defaults.dictionaryRepresentation()) \(UserDefaults.standard.dictionaryRepresentation())"
			#expect(saved.contains("lastLogin"))
			for secret in [session.accessToken, session.refreshToken, password] { #expect(!saved.contains(secret)) }
		}
	}
}
