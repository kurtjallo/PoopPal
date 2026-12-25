import Testing
@testable import PoopPal

struct WebsiteTests {
	@Test func `the app links to the privacy policy and support of its own website`() throws {
		let website = try #require(Website(domain: "pal.example"))
		#expect(website.privacyPolicy.absoluteString == "https://pal.example/privacy/")
		#expect(website.support.absoluteString == "https://pal.example/support/")
	}

	@Test(arguments: [nil, ""])
	func `a build without a website shows no dead links`(domain: String?) {
		#expect(Website(domain: InviteLinks(domain: domain).domain) == nil)
	}
}
