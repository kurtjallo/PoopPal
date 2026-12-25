import Foundation

/// The pages of our website that the app links to.
nonisolated struct Website {
	let privacyPolicy: URL
	let support: URL

	/// Nil if this build has no website, so the app shows no dead links.
	init?(domain: String?) {
		guard
			let domain,
			let privacyPolicy = URL(string: "https://\(domain)/privacy/"),
			let support = URL(string: "https://\(domain)/support/")
		else { return nil }
		self.privacyPolicy = privacyPolicy
		self.support = support
	}

	/// Invite links use the same address.
	static let ours = Website(domain: InviteLinks(Bundle.main.infoDictionary ?? [:]).domain)
}
