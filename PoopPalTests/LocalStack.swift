import Foundation
import Supabase
import Synchronization
import Testing
@testable import PoopPal

nonisolated private let settings = ProcessInfo.processInfo.environment
/// The same as in `local-stack.mjs`.
nonisolated private let googleClient = "123-test.apps.googleusercontent.com"

/// New in every test, so a search for one person cannot find another.
struct Person {
	let name: String
	let appleID = UUID().uuidString.lowercased()
	let googleID = UUID().uuidString.lowercased()
	/// The address of this person's phone at Apple.
	let device = String((0..<64).map { _ in "0123456789abcdef".randomElement()! })
	var email: String { "\(appleID)@privaterelay.example" }

	init(_ name: String) { self.name = "\(name) \(UUID().uuidString.prefix(8))" }
}

extension Result where Failure == any Error {
	init(_ call: () async throws -> Success) async {
		do { self = .success(try await call()) } catch { self = .failure(error) }
	}
}

/// An entry as the server stores it, so that two phones compare to the millisecond.
struct Row: Hashable {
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
struct Phone {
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

nonisolated final class SavedLogin: AuthLocalStorage {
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

/// Talks to `local-stack.mjs` and its fake Apple, Google, and Cloudflare.
struct LocalStack {
	struct Failure: Error { let message: String }

	nonisolated static let isRunning = settings["LOCAL_STACK_URL"] != nil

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
			"sub": kind == .google ? person.googleID : person.appleID, "email": person.email, "nonce": nonce.hash,
			"name": person.name, "provider": kind.rawValue,
			"audience": kind == .google ? googleClient : try #require(Bundle.main.bundleIdentifier),
		]
		let answer = try JSONDecoder().decode([String: String].self, from: await ask("APPLE", "/login", json(request)))
		return TokenLogin(idToken: try #require(answer["idToken"]), nonce: nonce.value, name: person.name, accessToken: answer["accessToken"])
	}

	/// Google's website and token server are fake. Everything that the app does between them is real.
	func login(_ person: Person, from kind: LoginKind = .apple) async throws -> Login {
		guard kind == .google else { return .apple(try await token(person, from: .apple)) }
		let session = URLSessionConfiguration.ephemeral
		session.protocolClasses = [GoogleDetour.self]
		let login = try await GoogleSignIn(clientID: googleClient).login(session: URLSession(configuration: session)) { page, _ in
			let request = ["page": page.absoluteString, "sub": person.googleID, "email": person.email, "name": person.name]
			let answer = String(decoding: try await ask("APPLE", "/google/page", json(request)), as: UTF8.self)
			return try #require(URL(string: answer))
		}
		return .google(try #require(login))
	}

	/// What Cloudflare gives a phone that passed the check for robots. The server accepts it once.
	func robotToken() async throws -> String { String(decoding: try await ask("APPLE", "/robot-token"), as: UTF8.self) }

	func login(_ person: Person, password: String) async throws -> Login {
		.email(person.email, .password(password, robotToken: try await robotToken()))
	}

	/// Makes an account with an email and password, as a person does.
	func signUp(_ phone: Phone, as person: Person, password: String) async throws {
		try await phone.account.signUp(email: person.email, password: password, robotToken: robotToken())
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
				return String(try #require(html.firstMatch(of: />([0-9]{10})</)).1)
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

/// Sends the request for `oauth2.googleapis.com` to the fake Google.
private nonisolated final class GoogleDetour: URLProtocol {
	override class func canInit(with request: URLRequest) -> Bool { request.url?.absoluteString == "https://oauth2.googleapis.com/token" }
	override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
	override func stopLoading() {}

	override func startLoading() {
		var detour = URLRequest(url: URL(string: settings["LOCAL_STACK_APPLE"]! + "/google/token")!)
		detour.httpMethod = request.httpMethod
		detour.httpBodyStream = request.httpBodyStream
		detour.allHTTPHeaderFields = request.allHTTPHeaderFields
		nonisolated(unsafe) let this = self
		URLSession.shared.dataTask(with: detour) { data, response, error in
			guard let data, let response else {
				this.client?.urlProtocol(this, didFailWithError: error ?? URLError(.unknown))
				return
			}
			this.client?.urlProtocol(this, didReceive: response, cacheStoragePolicy: .notAllowed)
			this.client?.urlProtocol(this, didLoad: data)
			this.client?.urlProtocolDidFinishLoading(this)
		}.resume()
	}
}
