import AuthenticationServices
import CryptoKit
import Foundation

/// One sign-in with Google, as in "OAuth 2.0 for iOS & Desktop Apps". It needs no client secret:
/// Google sends the answer to an address that belongs to this app, and only this sign-in can use it.
nonisolated struct GoogleSignIn {
	let clientID: String
	let nonce = Nonce()
	/// Google sends it back, so an answer to another sign-in is noticed.
	let state = Nonce().value
	/// Google first gets only its hash. A stolen code is useless without the value.
	let verifier = Nonce().value

	init(clientID: String) { self.clientID = clientID }

	/// The client ID, backwards. iOS sends addresses that start with it to this app.
	var callbackScheme: String { clientID.split(separator: ".").reversed().joined(separator: ".") }
	private var callback: String { "\(callbackScheme):/oauth2redirect" }

	var page: URL {
		var page = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
		page.queryItems = [
			URLQueryItem(name: "client_id", value: clientID),
			URLQueryItem(name: "redirect_uri", value: callback),
			URLQueryItem(name: "response_type", value: "code"),
			URLQueryItem(name: "scope", value: "openid email profile"),
			URLQueryItem(name: "state", value: state),
			URLQueryItem(name: "nonce", value: nonce.hash),
			URLQueryItem(name: "code_challenge", value: Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))),
			URLQueryItem(name: "code_challenge_method", value: "S256"),
			// Without this, Google can pick an account without asking.
			URLQueryItem(name: "prompt", value: "select_account"),
		]
		return page.url!
	}

	/// Nil if the person closed Google's page or said no there. Nothing went wrong then.
	/// The default session saves nothing on the phone.
	func login(
		session: URLSession = URLSession(configuration: .ephemeral),
		openPage: (_ page: URL, _ callbackScheme: String) async throws -> URL
	) async throws -> TokenLogin? {
		let answer: URL
		do {
			answer = try await openPage(page, callbackScheme)
		} catch ASWebAuthenticationSessionError.canceledLogin {
			return nil
		}
		guard let code = try code(from: answer) else { return nil }
		return try await login(code: code, session: session)
	}

	private func code(from answer: URL) throws -> String? {
		let items = URLComponents(url: answer, resolvingAgainstBaseURL: false)?.queryItems ?? []
		func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
		guard answer.scheme?.lowercased() == callbackScheme.lowercased(), value("state") == state else {
			throw ServerError.unavailable
		}
		if value("error") == "access_denied" { return nil }
		guard value("error") == nil, let code = value("code"), !code.isEmpty else { throw ServerError.unavailable }
		return code
	}

	private func login(code: String, session: URLSession) async throws -> TokenLogin {
		struct Answer: Decodable { let id_token: String, access_token: String }
		var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
		request.httpMethod = "POST"
		request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
		request.httpBody = Self.form([
			"client_id": clientID, "code": code, "code_verifier": verifier,
			"grant_type": "authorization_code", "redirect_uri": callback,
		])
		let data: Data, response: URLResponse
		do {
			(data, response) = try await session.data(for: request)
		} catch {
			throw ServerError.noConnection
		}
		// The errors of Google and of the decoder can quote the answer, so they go no further.
		guard
			(response as? HTTPURLResponse)?.statusCode == 200,
			let answer = try? JSONDecoder().decode(Answer.self, from: data)
		else { throw ServerError.unavailable }
		return TokenLogin(
			idToken: answer.id_token, nonce: nonce.value, name: Self.name(in: answer.id_token), accessToken: answer.access_token
		)
	}

	/// Only a suggestion for the name question. Supabase checks the signature of the token.
	private static func name(in idToken: String) -> String? {
		struct Claims: Decodable { let name: String? }
		let parts = idToken.split(separator: ".")
		guard parts.count == 3 else { return nil }
		var text = String(parts[1]).replacing("-", with: "+").replacing("_", with: "/")
		text += String(repeating: "=", count: (4 - text.count % 4) % 4)
		return Data(base64Encoded: text).flatMap { try? JSONDecoder().decode(Claims.self, from: $0) }?.name
	}

	private static func form(_ fields: [String: String]) -> Data {
		let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
		let pairs = fields.map { "\($0)=\($1.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }
		return Data(pairs.joined(separator: "&").utf8)
	}

	private static func base64URL(_ data: Data) -> String {
		data.base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
	}
}
