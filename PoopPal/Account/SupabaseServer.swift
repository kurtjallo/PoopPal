import Foundation
import Supabase

struct SupabaseServer: AccountServer {
	/// The server allows 1,000 rows for each request.
	private static let pageSize = 1000

	let client: SupabaseClient

	/// The shared session would keep copies of the log in a cache on disk.
	static var connection: URLSessionConfiguration {
		let connection = URLSessionConfiguration.ephemeral
		connection.timeoutIntervalForRequest = 30
		return connection
	}

	/// Nil if this build has no server. `Config/PoopPal.xcconfig` holds the address.
	init?(_ settings: [String: Any]) {
		guard
			let address = settings["SupabaseURL"] as? String,
			let url = URL(string: address), url.scheme != nil, url.host() != nil,
			let key = settings["SupabasePublishableKey"] as? String, !key.isEmpty
		else { return nil }
		self.init(url: url, key: key)
	}

	init(url: URL, key: String, loginStorage: any AuthLocalStorage = KeychainLocalStorage()) {
		client = SupabaseClient(
			supabaseURL: url,
			supabaseKey: key,
			options: SupabaseClientOptions(
				// The other flow is for links in emails. It would save a value for each email that we send.
				auth: .init(storage: loginStorage, flowType: .implicit, emitLocalSessionAsInitialSession: true),
				global: .init(session: URLSession(configuration: Self.connection))
			)
		)
	}

	var signedInUser: UUID? { client.auth.currentSession?.user.id }

	func signIn(with login: Login) async throws -> UUID {
		try await translatingErrors {
			switch login {
			case .apple(let token): return try await signIn(with: token, from: .apple)
			case .google(let token): return try await signIn(with: token, from: .google)
			case .email(let email, .password(let password, let robotToken)):
				return try await client.auth.signIn(email: email, password: password, captchaToken: robotToken).user.id
			case .email(let email, .code(let code, let password, let purpose)):
				let type: EmailOTPType = purpose == .newAccount ? .signup : .recovery
				let user = try await client.auth.verifyOTP(email: email, token: code, type: type).user.id
				// Also for a new account: with the code, the server forgets the password of whoever signed up with this email.
				try await savePassword(password)
				return user
			}
		}
	}

	private func signIn(with login: TokenLogin, from provider: OpenIDConnectCredentials.Provider) async throws -> UUID {
		let credentials = OpenIDConnectCredentials(
			provider: provider, idToken: login.idToken, accessToken: login.accessToken, nonce: login.nonce
		)
		return try await client.auth.signInWithIdToken(credentials: credentials).user.id
	}

	private func savePassword(_ password: String) async throws {
		do {
			try await client.auth.update(user: UserAttributes(password: password))
		} catch let error as AuthError where error.errorCode == .samePassword {
			// It is saved already.
		} catch let error as AuthError where error.errorCode == .weakPassword {
			throw ServerError.weakPassword
		} catch {
			throw ServerError.passwordNotSaved
		}
	}

	func signUp(email: String, password: String, robotToken: String) async throws {
		try await translatingErrors {
			do {
				let answer = try await client.auth.signUp(email: email, password: password, captchaToken: robotToken)
				// Only a server with wrong settings lets people in without a code.
				if answer.session != nil {
					await signOut()
					throw ServerError.unavailable
				}
			} catch let error as AuthError where error.errorCode == .userAlreadyExists {
				// Our settings hide this. If they ever do not, the app still does.
			}
		}
	}

	func sendCode(to email: String, for purpose: CodePurpose, robotToken: String) async throws {
		try await translatingErrors {
			do {
				switch purpose {
				case .newAccount: try await client.auth.resend(email: email, type: .signup, captchaToken: robotToken)
				case .forgottenPassword: try await client.auth.resetPasswordForEmail(email, captchaToken: robotToken)
				}
			} catch let error as AuthError where error.errorCode == .overEmailSendRateLimit {
				// The server says this only about an email with an account.
			}
		}
	}

	func loginKinds() async -> Set<LoginKind> {
		// The saved login can miss a kind that joined the account with that same login.
		let identities = (try? await client.auth.userIdentities()) ?? []
		return Set(identities.compactMap { LoginKind(rawValue: $0.provider) })
	}

	func signOut() async {
		// Removes the saved login first and then tells the server, so an error here changes nothing on the phone.
		try? await client.auth.signOut(scope: .local)
	}

	func profile(of owner: UUID) async throws -> Profile? {
		try await signedIn(as: owner) {
			let rows: [ProfileRow] = try await client.from("profiles")
				.select("display_name,time_zone,sharing_paused").eq("id", value: owner).execute().value
			return rows.first.map {
				Profile(name: $0.display_name, timeZone: $0.time_zone, isSharingPaused: $0.sharing_paused)
			}
		}
	}

	func saveProfile(of owner: UUID, name: String, timeZone: String) async throws {
		try await signedIn(as: owner) {
			let row = ["id": owner.uuidString, "display_name": name, "time_zone": timeZone]
			try await client.from("profiles").upsert(row, onConflict: "id", returning: .minimal).execute()
		}
	}

	func saveName(_ name: String, of owner: UUID) async throws {
		nonisolated struct Row: Decodable { let display_name: String }
		try await signedIn(as: owner) {
			let rows: [Row] = try await client.from("profiles").update(["display_name": name])
				.eq("id", value: owner).select("display_name").execute().value
			// The answer proves the change.
			guard rows.first?.display_name == name else { throw ServerError.unavailable }
		}
	}

	func saveTimeZone(_ timeZone: String, of owner: UUID) async throws {
		try await signedIn(as: owner) {
			try await client.from("profiles")
				.update(["time_zone": timeZone], returning: .minimal).eq("id", value: owner).execute()
		}
	}

	func saveSharingPaused(_ isPaused: Bool, of owner: UUID) async throws {
		nonisolated struct Row: Decodable { let sharing_paused: Bool }
		try await signedIn(as: owner) {
			let rows: [Row] = try await client.from("profiles").update(["sharing_paused": isPaused])
				.eq("id", value: owner).select("sharing_paused").execute().value
			// The answer proves the change.
			guard rows.first?.sharing_paused == isPaused else { throw ServerError.unavailable }
		}
	}

	func upload(_ entry: LogEntry, owner: UUID) async throws {
		try await signedIn(as: owner) {
			try await client.from("entries")
				.upsert(ServerEntry(entry, owner: owner), onConflict: "owner_id,id", returning: .minimal).execute()
		}
	}

	func deleteEntry(_ id: LogEntry.ID, owner: UUID) async throws {
		try await signedIn(as: owner) {
			try await client.rpc("delete_entry", params: ["entry_id": id]).execute()
		}
	}

	func notifyFriends() async {
		try? await client.functions.invoke("notify-friends", options: .init(timeoutInterval: 10))
	}

	func entries(of owner: UUID, after last: UUID?) async throws -> [DownloadedEntry] {
		let rows: [ServerEntry] = try await page(of: "entries", columns: ServerEntry.columns, owner: owner, after: last)
		return rows.map { DownloadedEntry(id: $0.id, entry: $0.entry) }
	}

	func deletedEntries(of owner: UUID, after last: UUID?) async throws -> [LogEntry.ID] {
		nonisolated struct Row: Decodable { let id: UUID }
		let rows: [Row] = try await page(of: "deleted_entries", columns: "id", owner: owner, after: last)
		return rows.map(\.id)
	}

	func deleteAccount(_ owner: UUID, appleCode: String?) async throws -> Bool {
		nonisolated struct Answer: Decodable { let apple_revoked: Bool }
		return try await signedIn(as: owner) {
			let body = appleCode.map { ["apple_authorization_code": $0] } ?? [:]
			let answer: Answer = try await client.functions.invoke("delete-account", options: .init(body: body))
			return answer.apple_revoked
		}
	}

	private func page<Row: Decodable & Sendable>(
		of table: String, columns: String, owner: UUID, after last: UUID?
	) async throws -> [Row] {
		try await signedIn(as: owner) {
			var query = client.from(table).select(columns).eq("owner_id", value: owner)
			if let last { query = query.gt("id", value: last) }
			return try await query.order("id").limit(Self.pageSize).execute().value
		}
	}

	/// Renews an expired login first. Without this step, the client would send the request with no login.
	@discardableResult
	func signedIn<Value>(as owner: UUID, _ call: () async throws -> Value) async throws -> Value {
		try await translatingErrors {
			guard try await client.auth.session.user.id == owner else { throw ServerError.signedOut }
			return try await call()
		}
	}

	private func translatingErrors<Value>(_ call: () async throws -> Value) async throws -> Value {
		do {
			return try await call()
		} catch {
			try Task.checkCancellation()
			throw Self.serverError(error)
		}
	}

	static func serverError(_ error: any Error) -> ServerError {
		switch error {
		case let error as ServerError: error
		case is URLError: .noConnection
		case AuthError.sessionMissing: .signedOut
		case let error as AuthError: loginError(error.errorCode)
		case FunctionsError.httpError(code: 401, _): .signedOut
		case let error as PostgrestError where error.message.contains("display_name_is_polite"): .nameNotAllowed
		// Postgres error classes 22 and 23 are about the data itself.
		case let error as PostgrestError where ["22", "23"].contains(error.code?.prefix(2)): .refused
		case let error as PostgrestError where error.message == "profile_required": .signedOut
		// The database functions say no with this code, for example for an invite that does not work.
		case let error as PostgrestError where error.code == "P0001": .refused
		default: .unavailable
		}
	}

	private static func loginError(_ code: ErrorCode) -> ServerError {
		switch code {
		case .invalidCredentials: .wrongEmailOrPassword
		case .emailNotConfirmed: .emailNotConfirmed
		case .validationFailed, ErrorCode("email_address_invalid"): .badEmail
		case .otpExpired: .wrongCode
		case .weakPassword: .weakPassword
		case .captchaFailed: .robotCheckFailed
		case .overEmailSendRateLimit, .overRequestRateLimit: .tooManyTries
		default: .unavailable
		}
	}
}

private nonisolated struct ProfileRow: Decodable {
	let display_name: String
	let time_zone: String
	let sharing_paused: Bool
}

/// A row of the `entries` table. The names match the columns.
nonisolated struct ServerEntry: Codable, Equatable {
	static let columns = "id,owner_id,kind,occurred_at,local_day,shape,size,color,color_cause,symptoms,on_period"

	let id: UUID
	let owner_id: UUID
	let kind: String
	let occurred_at: Date
	let local_day: String
	let shape: Int?
	let size: String?
	let color: String?
	let color_cause: String?
	let symptoms: [String]
	let on_period: Bool

	init(_ entry: LogEntry, owner: UUID) {
		id = entry.id
		owner_id = owner
		kind = entry.poop == nil ? "check_in" : "poop"
		occurred_at = entry.occurredAt
		local_day = entry.localDay.text
		shape = entry.poop?.shape.rawValue
		size = entry.poop?.size.rawValue
		color = entry.poop?.color.rawValue
		color_cause = entry.poop?.colorCause?.rawValue
		symptoms = entry.symptoms.map(\.rawValue).sorted()
		on_period = entry.isOnPeriod
	}

	/// Sends empty fields as null. If they were left out, an edit could not clear an old value on the server.
	func encode(to encoder: any Encoder) throws {
		var row = encoder.container(keyedBy: CodingKeys.self)
		try row.encode(id, forKey: .id)
		try row.encode(owner_id, forKey: .owner_id)
		try row.encode(kind, forKey: .kind)
		try row.encode(Self.text(occurred_at), forKey: .occurred_at)
		try row.encode(local_day, forKey: .local_day)
		try row.encode(shape, forKey: .shape)
		try row.encode(size, forKey: .size)
		try row.encode(color, forKey: .color)
		try row.encode(color_cause, forKey: .color_cause)
		try row.encode(symptoms, forKey: .symptoms)
		try row.encode(on_period, forKey: .on_period)
	}

	/// To the nearest millisecond. Date formats cut digits off instead,
	/// so midnight could turn into 23:59:59.999 of the day before.
	static func text(_ date: Date) -> String {
		let milliseconds = (date.timeIntervalSinceReferenceDate * 1000).rounded()
		return Date(timeIntervalSinceReferenceDate: (milliseconds + 0.5) / 1000)
			.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
	}

	var entry: LogEntry? {
		let known = symptoms.compactMap(Symptom.init)
		guard let day = LocalDay(local_day), known.count == symptoms.count, let kind = entryKind else { return nil }
		var entry = LogEntry(id: id, kind: kind, occurredAt: occurred_at, symptoms: Set(known), isOnPeriod: on_period)
		entry.localDay = day
		return entry
	}

	private var entryKind: LogEntry.Kind? {
		if kind == "check_in" { return .checkIn }
		guard
			kind == "poop",
			let shape = shape.flatMap(StoolShape.init),
			let size = size.flatMap(StoolSize.init),
			let color = color.flatMap(StoolColor.init)
		else { return nil }
		let cause = color_cause.flatMap(ColorCause.init)
		if color_cause != nil, cause == nil { return nil }
		return .poop(Poop(shape: shape, size: size, color: color, colorCause: cause))
	}
}
