import Foundation

/// An invite that someone opened. The code can add a friend, so keep it in memory only and never log it.
nonisolated enum OpenedInvite: Hashable, Identifiable, Sendable {
	case code(String)
	/// An invite link with a missing or damaged code.
	case broken

	var id: Self { self }
}

/// The code stays after `#`, so a browser never sends it to the website.
nonisolated struct InviteLinks: Sendable {
	static let appScheme = "com.kurtjallo.pooppal"

	/// Nil if this build has no website. Links then open the app directly.
	let domain: String?

	init(domain: String?) {
		self.domain = domain.flatMap { $0.isEmpty ? nil : $0.lowercased() }
	}

	init(_ settings: [String: Any]) {
		self.init(domain: settings["InviteDomain"] as? String)
	}

	func link(for code: String) -> URL? {
		let start = domain.map { "https://\($0)/i/#" } ?? "\(Self.appScheme)://i/#"
		return URL(string: start + code)
	}

	/// Nil if the link is not an invite. Ignores extra parameters, because some apps add them to links.
	func open(_ url: URL) -> OpenedInvite? {
		guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false), isInvite(parts) else { return nil }
		guard let code = parts.percentEncodedFragment, code.wholeMatch(of: /[A-Za-z0-9_-]{1,128}/) != nil else { return .broken }
		return .code(code)
	}

	private func isInvite(_ parts: URLComponents) -> Bool {
		switch parts.scheme?.lowercased() {
		case Self.appScheme: parts.host == "i" && ["", "/"].contains(parts.path)
		case "https": domain != nil && parts.host?.lowercased() == domain && ["/i", "/i/"].contains(parts.path)
		default: false
		}
	}
}
