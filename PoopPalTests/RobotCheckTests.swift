import Testing
import UIKit
import WebKit
@testable import PoopPal

/// The real page in a real web view. Only Cloudflare's script is replaced, so the tests need no network.
@Suite(.serialized) struct RobotCheckTests {
	private let check = RobotCheck()

	/// `script` stands in for Cloudflare's. It gets the `options` that the page passes on.
	private func page(_ script: String) throws -> RobotCheckPage {
		var page = try #require(RobotCheckPage(["TurnstileSiteKey": "0xkey", "InviteDomain": "Pal.example"]))
		let fake = "<script>const turnstile = { render: (target, options) => { \(script) } }; start()</script>"
		let html = page.html.replacing(/<script src=.*<\/script>/, with: fake)
		try #require(html != page.html)
		page.html = html
		return page
	}

	/// Starts a check, and puts its web view in the window, as the app does.
	/// The limit is longer than in the app, because GitHub's Macs can need more than 30 seconds for their first web view.
	private func start(_ page: RobotCheckPage, within limit: Duration = .seconds(180)) async throws -> Task<String, any Error> {
		let task = Task { try await check.token(from: page, within: limit) }
		while check.webView == nil { await Task.yield() }
		let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first
		let webView = try #require(check.webView)
		window?.addSubview(webView)
		return Task {
			defer { webView.removeFromSuperview() }
			return try await task.value
		}
	}

	private func wait(until isTrue: () -> Bool) async throws {
		for _ in 0..<9_000 where !isTrue() { try await Task.sleep(for: .milliseconds(20)) }
		try #require(isTrue())
	}

	@Test func `the page belongs to our domain and has our key`() throws {
		let page = try #require(RobotCheckPage(["TurnstileSiteKey": "0xkey", "InviteDomain": "Pal.example"]))
		#expect(page.address.absoluteString == "https://pal.example/")
		#expect(page.html.contains(#"sitekey: "0xkey""#))
		// A key from a wrong setting must not become part of the page's code.
		#expect(RobotCheckPage(["TurnstileSiteKey": #"x", evil: ""#, "InviteDomain": "pal.example"]) == nil)
	}

	@Test func `a person who passes sees nothing, and nothing is left`() async throws {
		let task = try await start(page("options.callback('token-of-' + options.sitekey + location.origin)"))
		weak var webView = check.webView
		#expect(webView?.configuration.websiteDataStore.isPersistent == false)
		#expect(try await task.value == "token-of-0xkeyhttps://pal.example")
		#expect(check.webView == nil)
		try await wait { webView == nil }
		#expect(!check.needsPerson)
	}

	@Test func `each call gets a token of its own page`() async throws {
		let page = try page("options.callback(crypto.randomUUID())")
		let first = try await start(page).value
		#expect(try await start(page).value != first)
	}

	@Test func `the app shows the box only when Cloudflare asks for a person`() async throws {
		let task = try await start(page("options['before-interactive-callback'](); setTimeout(() => options.callback('t'), 1000)"))
		try await wait { check.needsPerson }
		#expect(try await task.value == "t")
		#expect(!check.needsPerson)
	}

	@Test func `closing the box is not an error`() async throws {
		let task = try await start(page("options['before-interactive-callback']()"))
		try await wait { check.needsPerson }
		check.cancel()
		await #expect(throws: CancellationError.self) { try await task.value }
		#expect(check.webView == nil)
	}

	@Test(arguments: ["error-callback", "timeout-callback", "unsupported-callback"])
	func `a check that fails says so`(callback: String) async throws {
		let task = try await start(page("options['\(callback)']('300010')"))
		await #expect(throws: ServerError.robotCheckFailed) { try await task.value }
	}

	@Test func `a check that never answers ends`() async throws {
		let task = try await start(page(""), within: .milliseconds(300))
		await #expect(throws: ServerError.robotCheckFailed) { try await task.value }
		#expect(check.webView == nil)
	}

	@Test func `a script that does not load means no connection`() async throws {
		var page = try #require(RobotCheckPage(["TurnstileSiteKey": "0xkey", "InviteDomain": "pal.example"]))
		// Nothing listens there.
		page.html = page.html.replacing("https://challenges.cloudflare.com/", with: "https://127.0.0.1:9/")
		let task = try await start(page)
		await #expect(throws: ServerError.noConnection) { try await task.value }
	}
}
