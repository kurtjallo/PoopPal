import Foundation
import Testing
@testable import PoopPal

struct InviteLinkTests {
	private let code = "0123456789abcdef0123456789abcdef"
	private let site = InviteLinks(domain: "pal.example")
	private let noSite = InviteLinks(["InviteDomain": ""])

	private func open(_ text: String, _ links: InviteLinks) throws -> OpenedInvite? {
		links.open(try #require(URL(string: text)))
	}

	@Test func `a new link opens on the phone of the friend`() throws {
		#expect(site.link(for: code)?.absoluteString == "https://pal.example/i/#\(code)")
		#expect(noSite.link(for: code)?.absoluteString == "com.kurtjallo.pooppal://i/#\(code)")
		for links in [site, noSite] {
			#expect(links.open(try #require(links.link(for: code))) == .code(code))
		}
	}

	@Test func `both forms work, with extra parameters and other letter cases`() throws {
		for link in [
			"https://pal.example/i/#\(code)", "https://PAL.example/i#\(code)",
			"https://pal.example/i/?utm_source=mail&x=1#\(code)", "HTTPS://pal.example/i/#\(code)",
			"com.kurtjallo.pooppal://i/#\(code)", "com.kurtjallo.PoopPal://i#\(code)", "com.kurtjallo.pooppal://i/?a=b#\(code)",
		] {
			#expect(try open(link, site) == .code(code), "\(link)")
		}
	}

	@Test func `an invite with a missing or damaged code is broken`() throws {
		for link in [
			"https://pal.example/i/", "https://pal.example/i/#", "https://pal.example/i/?code=\(code)",
			"https://pal.example/i/#\(code)%20", "https://pal.example/i/#a/b", "https://pal.example/i/#\(code)&x=1",
			"com.kurtjallo.pooppal://i/", "com.kurtjallo.pooppal://i/#%00", "com.kurtjallo.pooppal://i/#" + String(repeating: "a", count: 129),
		] {
			#expect(try open(link, site) == .broken, "\(link)")
		}
	}

	@Test func `other links are not invites`() throws {
		for link in [
			"https://evil.example/i/#\(code)", "https://pal.example.evil.example/i/#\(code)", "http://pal.example/i/#\(code)",
			"https://pal.example/#\(code)", "https://pal.example/privacy/#\(code)", "https://pal.example/i/more#\(code)",
			"com.kurtjallo.pooppal://other/#\(code)", "com.kurtjallo.pooppal:i/#\(code)", "mailto:i@pal.example",
		] {
			#expect(try open(link, site) == nil, "\(link)")
		}
		#expect(try open("https://pal.example/i/#\(code)", noSite) == nil)
	}
}
