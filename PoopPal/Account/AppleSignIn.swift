import AuthenticationServices
import CryptoKit

/// A random value that ties the answer of Apple or Google to one sign-in, so a stolen answer cannot be used again.
/// They get the hash. The server gets the value and compares.
nonisolated struct Nonce {
	let value = (0..<32).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max)) }.joined()

	var hash: String {
		SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
	}
}

extension ASAuthorizationAppleIDRequest {
	/// Supabase rejects a login without an email. People can hide their real one in Apple's sheet.
	func prepareSignIn(_ nonce: Nonce) {
		requestedScopes = [.fullName, .email]
		self.nonce = nonce.hash
	}
}

extension TokenLogin {
	init?(_ authorization: ASAuthorization, nonce: Nonce) {
		guard
			let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
			let token = credential.identityToken
		else { return nil }
		self.init(
			idToken: String(decoding: token, as: UTF8.self),
			nonce: nonce.value,
			name: credential.fullName?.formatted()
		)
	}
}
