import AuthenticationServices
import CryptoKit
import Foundation
import Supabase
import Synchronization
import Testing
@testable import PoopPal

/// The three ways to sign in. `AccountTests` covers what comes after them.
struct SignInTests {
	private let server = FakeServer()
	private let defaults = UserDefaults(suiteName: UUID().uuidString)!
	private let store = try! EntryStore.inMemory()
	private let entry = LogEntry(kind: .checkIn, occurredAt: Date(timeIntervalSince1970: 1_798_804_800), symptoms: [.fever])
	private let email = "alex@example.com"
	private let apple = Login.apple(TokenLogin(idToken: "apple", nonce: "n", name: "Alex"))
	private let google = Login.google(TokenLogin(idToken: "google", nonce: "n", name: "Alex", accessToken: "a"))

	/// The app after a new start.
	private func app() -> Account { Account(store: store, server: server, defaults: defaults) }

	private func finish(_ account: Account) async throws {
		if case .name = account.question { try await account.answerName("Alex") }
		await account.waitForSync()
		#expect(account.phase == .signedIn)
	}

	/// Signs up, and returns what the person types from the email.
	private func newEmailLogin(_ account: Account, password: String = "password-1") async throws -> Login {
		try await account.signUp(email: email, password: password, robotToken: "r")
		return .email(email, .code(try #require(server.codes[email]), newPassword: password, .newAccount))
	}

	private func login(_ kind: LoginKind, for account: Account) async throws -> Login {
		switch kind {
		case .apple: apple
		case .google: google
		case .email: try await newEmailLogin(account)
		}
	}

	// MARK: After each kind of login

	@Test(arguments: [LoginKind.apple, .google, .email])
	func `each kind asks for the name, and only then uploads the log`(kind: LoginKind) async throws {
		try store.save(entry)
		let account = app()
		try await account.signIn(with: login(kind, for: account))
		#expect(account.question == .name(suggestion: kind == .email ? "" : "Alex"))
		#expect(server.uploads.isEmpty)
		#expect(account.lastLogin == nil)
		try await finish(account)
		#expect(server.uploads.count == 1)
		#expect(account.lastLogin == kind)
		#expect(app().lastLogin == kind)
		#expect(app().phase == .signedIn)
	}

	@Test(arguments: [LoginKind.apple, .google, .email])
	func `each kind can stop at the name question, and nothing is left`(kind: LoginKind) async throws {
		try store.save(entry)
		let account = app()
		try await account.signIn(with: login(kind, for: account))
		await account.cancelSignIn()
		#expect(account.phase == .signedOut)
		#expect(server.signedInUser == nil)
		#expect(server.uploads.isEmpty)
		#expect(account.lastLogin == nil)
	}

	@Test(arguments: [LoginKind.apple, .google, .email])
	func `each kind keeps a log away from another person's account`(kind: LoginKind) async throws {
		try store.save(entry)
		let account = app()
		try await account.signIn(with: .apple(TokenLogin(idToken: "bo", nonce: "n", name: "Bo")))
		try await finish(account)
		try await account.signOut(erasingLog: false)

		try await account.signIn(with: login(kind, for: account))
		#expect(account.question == .replaceLog)
		// The page says how the owner of the log signed in, not how this person did.
		#expect(account.lastLogin == .apple)
		await account.cancelSignIn()
		#expect(store.entries == [entry])
		#expect(server.signedInUser == nil)
	}

	@Test(arguments: [LoginKind.apple, .google, .email])
	func `each kind can delete the account, and the app forgets the kind`(kind: LoginKind) async throws {
		try store.save(entry)
		let account = app()
		try await account.signIn(with: login(kind, for: account))
		try await finish(account)
		#expect(await account.usesApple() == (kind == .apple))
		#expect(try await account.deleteAccount(appleCode: kind == .apple ? "code" : nil) == (kind == .apple))
		#expect(account.phase == .signedOut)
		#expect(account.lastLogin == nil)
		#expect(store.entries == [entry])
	}

	@Test func `an account with Apple and Google asks Apple, however you signed in`() async throws {
		let account = app()
		try await account.signIn(with: google)
		try await finish(account)
		server.kinds[try #require(server.signedInUser)]?.insert(.apple)
		#expect(await account.usesApple())
	}

	@Test func `a connection that is gone for a moment does not make an email account ask Apple`() async throws {
		let account = app()
		try await account.signIn(with: newEmailLogin(account))
		try await finish(account)
		server.tellsLoginKinds = false
		server.beforeDownload = { [weak server] in server?.tellsLoginKinds = true }
		let ready = await account.prepareDeletion()
		#expect(ready.hasWholeLog)
		#expect(!ready.usesApple)
	}

	@Test func `without any answer about the logins, the app asks Apple`() async throws {
		let account = app()
		try await account.signIn(with: google)
		try await finish(account)
		server.kinds = [:]
		#expect(await account.usesApple())
	}

	@Test func `an account without Apple counts as deleted if only the answer got lost`() async throws {
		let account = app()
		try await account.signIn(with: google)
		try await finish(account)
		server.losesAnswers = true
		#expect(try await account.deleteAccount(appleCode: nil) == false)
		#expect(account.phase == .signedOut)
	}

	// MARK: Email and password

	@Test func `an email works only after the code`() async throws {
		let account = app()
		let login = try await newEmailLogin(account)
		await #expect(throws: ServerError.emailNotConfirmed) {
			try await account.signIn(with: .email(email, .password("password-1", robotToken: "r")))
		}
		await #expect(throws: ServerError.wrongCode) {
			try await account.signIn(with: .email(email, .code("0000000000", newPassword: "password-1", .newAccount)))
		}
		#expect(server.signedInUser == nil)
		#expect(server.people.isEmpty)
		try await account.signIn(with: login)
		try await finish(account)

		try await account.signOut(erasingLog: false)
		await #expect(throws: ServerError.wrongEmailOrPassword) {
			try await account.signIn(with: .email(email, .password("password-2", robotToken: "r")))
		}
		try await account.signIn(with: .email(email, .password("password-1", robotToken: "r")))
		#expect(account.phase == .signedIn)
	}

	@Test func `a person who signed up with your email first gets no working password`() async throws {
		try await app().signUp(email: email, password: "their-password", robotToken: "r")
		let account = app()
		try await account.signIn(with: newEmailLogin(account, password: "my-password"))
		#expect(server.passwords[email] == "my-password")
	}

	@Test func `their password is gone even if yours was not saved, and a new code sets it`() async throws {
		try await app().signUp(email: email, password: "their-password", robotToken: "r")
		let account = app()
		let login = try await newEmailLogin(account, password: "my-password")
		server.beforePasswordIsSaved = { throw ServerError.passwordNotSaved }
		await #expect(throws: ServerError.passwordNotSaved) { try await account.signIn(with: login) }
		#expect(account.phase == .signedOut)
		#expect(server.passwords[email] == nil)

		server.beforePasswordIsSaved = nil
		try await account.sendCode(to: email, for: .forgottenPassword, robotToken: "r")
		let code = try #require(server.codes[email])
		try await account.signIn(with: .email(email, .code(code, newPassword: "my-password", .forgottenPassword)))
		#expect(server.passwords[email] == "my-password")
	}

	@Test func `signing up twice sends no code and says nothing`() async throws {
		let account = app()
		try await account.signIn(with: newEmailLogin(account))
		try await finish(account)
		try await account.signOut(erasingLog: false)
		try await account.signUp(email: email, password: "password-2", robotToken: "r")
		try await account.sendCode(to: "nobody@example.com", for: .forgottenPassword, robotToken: "r")
		#expect(server.codes.isEmpty)
		#expect(server.passwords[email] == "password-1")
	}

	@Test func `a code from an email sets a new password`() async throws {
		let account = app()
		try await account.signIn(with: newEmailLogin(account))
		try await finish(account)
		try await account.signOut(erasingLog: false)

		try await account.sendCode(to: email, for: .forgottenPassword, robotToken: "r")
		let code = try #require(server.codes[email])
		try await account.signIn(with: .email(email, .code(code, newPassword: "password-2", .forgottenPassword)))
		#expect(account.phase == .signedIn)
		#expect(server.passwords[email] == "password-2")
	}

	@Test func `a reset that fails halfway signs out`() async throws {
		let account = app()
		try await account.signIn(with: newEmailLogin(account))
		try await finish(account)
		try await account.signOut(erasingLog: false)

		try await account.sendCode(to: email, for: .forgottenPassword, robotToken: "r")
		let code = try #require(server.codes[email])
		server.beforePasswordIsSaved = { throw ServerError.passwordNotSaved }
		await #expect(throws: ServerError.passwordNotSaved) {
			try await account.signIn(with: .email(email, .code(code, newPassword: "password-2", .forgottenPassword)))
		}
		#expect(account.phase == .signedOut)
		#expect(server.signedInUser == nil)
		#expect(server.passwords[email] == "password-1")
	}

	@Test func `a new sign-in waits until the one before it is gone`() async throws {
		let account = app()
		try await account.signIn(with: apple)
		server.beforeSignOutArrives = {
			try? await account.signIn(with: google)
			#expect(account.question == nil)
		}
		await account.cancelSignIn()
		#expect(server.signedInUser == nil)

		server.beforeSignOutArrives = nil
		try await account.signIn(with: google)
		try await finish(account)
	}

	/// The log on the phone belongs to this very account, so the owner alone cannot tell the two apart.
	@Test func `if the app closes during a reset, the login is dropped at the next start`() async throws {
		try store.save(entry)
		let account = app()
		try await account.signIn(with: newEmailLogin(account))
		try await finish(account)
		try await account.signOut(erasingLog: false)

		try await account.sendCode(to: email, for: .forgottenPassword, robotToken: "r")
		let code = try #require(server.codes[email])
		server.beforePasswordIsSaved = { [server] in
			#expect(server.signedInUser == store.owner)
			let restarted = app()
			#expect(restarted.phase == .signedOut)
			await restarted.appOpened()
			#expect(server.signedInUser == nil)
			throw ServerError.passwordNotSaved
		}
		try? await account.signIn(with: .email(email, .code(code, newPassword: "password-2", .forgottenPassword)))

		server.beforePasswordIsSaved = nil
		let restarted = app()
		try await restarted.signIn(with: .email(email, .password("password-1", robotToken: "r")))
		#expect(restarted.phase == .signedIn)
		#expect(app().phase == .signedIn)
	}

	@Test func `typing mistakes are found before anything is sent`() {
		#expect(cleanEmail(" alex@example.com\n") == "alex@example.com")
		for text in ["", "alex", "alex@", "@example.com", "a b@example.com", "a@b@c"] { #expect(cleanEmail(text) == nil, "\(text)") }
		#expect(cleanCode(" 12345 67890 ") == "1234567890")
		for text in ["", "123456789", "12345678901", "123456789a", "١٢٣٤٥٦٧٨٩٠"] { #expect(cleanCode(text) == nil, "\(text)") }
		#expect(NewPassword.isAllowed("12345678"))
		#expect(!NewPassword.isAllowed("1234567"))
		#expect(NewPassword.isAllowed(String(repeating: "a", count: 72)))
		#expect(!NewPassword.isAllowed(String(repeating: "a", count: 73)))
		#expect(!NewPassword.isAllowed(String(repeating: "é", count: 40)))
	}

	@Test(arguments: [
		("invalid_credentials", .wrongEmailOrPassword), ("email_not_confirmed", .emailNotConfirmed),
		("validation_failed", .badEmail), ("email_address_invalid", .badEmail), ("otp_expired", .wrongCode),
		("over_email_send_rate_limit", .tooManyTries), ("over_request_rate_limit", .tooManyTries),
		("captcha_failed", .robotCheckFailed), ("weak_password", .weakPassword), ("unexpected_failure", .unavailable),
	] as [(String, ServerError)])
	func `each answer of the login service has clear words, and never its own text`(code: String, expected: ServerError) {
		let response = HTTPURLResponse(url: URL(string: "https://example.test")!, statusCode: 400, httpVersion: nil, headerFields: nil)!
		let error = AuthError.api(message: "secret", errorCode: ErrorCode(code), underlyingData: Data(), underlyingResponse: response)
		#expect(SupabaseServer.serverError(error) == expected)
		#expect(!SignInView.words(for: expected).contains("secret"))
		#expect(!SignInView.words(for: error).contains("secret"))
	}

	@Test func `each problem that a person can fix has its own words`() {
		let problems: [ServerError] = [
			.noConnection, .wrongEmailOrPassword, .badEmail, .wrongCode, .weakPassword, .passwordNotSaved, .robotCheckFailed, .tooManyTries, .unavailable,
		]
		#expect(Set(problems.map { SignInView.words(for: $0) }).count == problems.count)
	}

	// MARK: Hidden choices

	@Test func `a build shows only the choices that have settings`() {
		let id = "123-abc.apps.googleusercontent.com"
		#expect(SignInChoices([:]).googleClientID == nil)
		#expect(!SignInChoices([:]).hasEmail)
		#expect(!SignInChoices(["GoogleClientID": "", "EmailSignIn": ""]).hasEmail)
		#expect(SignInChoices(["GoogleClientID": ""]).googleClientID == nil)
		#expect(SignInChoices(["GoogleClientID": "nonsense"]).googleClientID == nil)
		#expect(SignInChoices(["GoogleClientID": id]).googleClientID == id)
		// The server sends no email without the check for robots, and the check needs both a key and our domain.
		#expect(!SignInChoices(["EmailSignIn": "YES"]).hasEmail)
		#expect(!SignInChoices(["EmailSignIn": "YES", "TurnstileSiteKey": "", "InviteDomain": "pal.example"]).hasEmail)
		#expect(!SignInChoices(["EmailSignIn": "YES", "TurnstileSiteKey": "0xkey", "InviteDomain": ""]).hasEmail)
		#expect(!SignInChoices(["TurnstileSiteKey": "0xkey", "InviteDomain": "pal.example"]).hasEmail)
		#expect(SignInChoices(["EmailSignIn": "YES", "TurnstileSiteKey": "0xkey", "InviteDomain": "pal.example"]).hasEmail)
		#expect(Bundle.main.object(forInfoDictionaryKey: "GoogleClientID") is String)
		#expect(Bundle.main.object(forInfoDictionaryKey: "EmailSignIn") is String)
		#expect(Bundle.main.object(forInfoDictionaryKey: "TurnstileSiteKey") is String)
	}
}

/// Google's own steps, with a page and a server that the test controls.
@Suite(.serialized) struct GoogleSignInTests {
	private let google = GoogleSignIn(clientID: "123-abc.apps.googleusercontent.com")

	private var session: URLSession {
		let settings = URLSessionConfiguration.ephemeral
		settings.protocolClasses = [FakeGoogle.self]
		return URLSession(configuration: settings)
	}

	private func answer(_ query: String) -> URL { URL(string: "\(google.callbackScheme):/oauth2redirect?\(query)")! }

	private func login(_ answer: URL) async throws -> TokenLogin? {
		try await google.login(session: session) { _, _ in answer }
	}

	@Test func `the page asks for a code that only this sign-in can use`() throws {
		let items = try #require(URLComponents(url: google.page, resolvingAgainstBaseURL: false)?.queryItems)
		let values = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
		#expect(google.page.absoluteString.hasPrefix("https://accounts.google.com/o/oauth2/v2/auth?"))
		#expect(google.callbackScheme == "com.googleusercontent.apps.123-abc")
		#expect(values["redirect_uri"] == "com.googleusercontent.apps.123-abc:/oauth2redirect")
		#expect(values["scope"] == "openid email profile")
		#expect(values["state"] == google.state)
		#expect(values["nonce"] == google.nonce.hash)
		#expect(values["code_challenge_method"] == "S256")
		let hash = Data(SHA256.hash(data: Data(google.verifier.utf8))).base64EncodedString()
		#expect(values["code_challenge"] == hash.replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: ""))
		#expect(!google.page.absoluteString.contains(google.verifier))
		#expect(!google.page.absoluteString.contains(google.nonce.value))
		#expect(GoogleSignIn(clientID: google.clientID).state != google.state)
	}

	@Test func `a correct answer becomes a login with a name`() async throws {
		let claims = Data(#"{"name":"Zoë Ünal","sub":"1"}"#.utf8).base64EncodedString()
			.replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
		let token = "e30.\(claims).c2ln"
		FakeGoogle.next.withLock { $0 = (200, #"{"id_token":"\#(token)","access_token":"access","refresh_token":"r"}"#) }
		let login = try await login(answer("state=\(google.state)&code=4%2F0A%2Bb"))
		#expect(login == TokenLogin(idToken: token, nonce: google.nonce.value, name: "Zoë Ünal", accessToken: "access"))

		let form = Set(FakeGoogle.sent.withLock { $0 }.split(separator: "&").map(String.init))
		#expect(form == [
			"client_id=123-abc.apps.googleusercontent.com", "code=4%2F0A%2Bb", "code_verifier=\(google.verifier)",
			"grant_type=authorization_code", "redirect_uri=com.googleusercontent.apps.123-abc%3A%2Foauth2redirect",
		])
	}

	@Test func `closing the window or saying no is not an error`() async throws {
		let closed = try await google.login(session: session) { _, _ in throw ASWebAuthenticationSessionError(.canceledLogin) }
		#expect(closed == nil)
		#expect(try await login(answer("state=\(google.state)&error=access_denied")) == nil)
	}

	@Test(arguments: ["code=c", "state=wrong&code=c", "state=wrong&error=access_denied", "state=STATE", "state=STATE&code=", "state=STATE&error=server_error&code=c"])
	func `a wrong answer never reaches the token server`(query: String) async throws {
		FakeGoogle.sent.withLock { $0 = "nothing" }
		await #expect(throws: ServerError.unavailable) { try await login(answer(query.replacing("STATE", with: google.state))) }
		#expect(FakeGoogle.sent.withLock { $0 } == "nothing")
	}

	@Test func `an answer for another app is refused`() async throws {
		let other = try #require(URL(string: "other:/oauth2redirect?state=\(google.state)&code=c"))
		await #expect(throws: ServerError.unavailable) { try await login(other) }
	}

	@Test func `problems of Google's server have our own words`() async throws {
		let good = answer("state=\(google.state)&code=c")
		FakeGoogle.next.withLock { $0 = (400, #"{"error":"invalid_grant"}"#) }
		await #expect(throws: ServerError.unavailable) { try await login(good) }
		FakeGoogle.next.withLock { $0 = (200, "{}") }
		await #expect(throws: ServerError.unavailable) { try await login(good) }
		FakeGoogle.next.withLock { $0 = nil }
		await #expect(throws: ServerError.noConnection) { try await login(good) }
	}
}

/// Answers instead of oauth2.googleapis.com.
private nonisolated final class FakeGoogle: URLProtocol {
	/// Nil means that there is no connection.
	static let next = Mutex<(status: Int, body: String)?>(nil)
	static let sent = Mutex("")

	override class func canInit(with request: URLRequest) -> Bool { true }
	override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
	override func stopLoading() {}

	override func startLoading() {
		Self.sent.withLock { $0 = request.httpBodyStream.map(Self.text) ?? "" }
		guard let answer = Self.next.withLock({ $0 }), request.url?.absoluteString == "https://oauth2.googleapis.com/token" else {
			client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
			return
		}
		let response = HTTPURLResponse(url: request.url!, statusCode: answer.status, httpVersion: nil, headerFields: nil)!
		client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
		client?.urlProtocol(self, didLoad: Data(answer.body.utf8))
		client?.urlProtocolDidFinishLoading(self)
	}

	private static func text(_ stream: InputStream) -> String {
		stream.open()
		defer { stream.close() }
		var data = Data(), buffer = [UInt8](repeating: 0, count: 4096)
		while case let size = stream.read(&buffer, maxLength: buffer.count), size > 0 { data.append(contentsOf: buffer[..<size]) }
		return String(decoding: data, as: UTF8.self)
	}
}
