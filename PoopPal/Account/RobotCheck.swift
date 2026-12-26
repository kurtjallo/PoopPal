import Foundation
import Observation
import UIKit
import WebKit

/// The page that runs Cloudflare's check for robots (Turnstile). Both values are public.
nonisolated struct RobotCheckPage: Equatable, Sendable {
	/// Cloudflare accepts the key only on the domain of our website. Nothing loads from there.
	let address: URL
	var html: String

	/// Nil if this build lacks the key or the domain. `Config/PoopPal.xcconfig` holds both.
	init?(_ settings: [String: Any]) {
		guard
			let key = settings["TurnstileSiteKey"] as? String, key.wholeMatch(of: /[A-Za-z0-9_-]+/) != nil,
			let domain = InviteLinks(settings).domain, let address = URL(string: "https://\(domain)/"), address.host() != nil
		else { return nil }
		self.address = address
		html = """
			<!DOCTYPE html>
			<html lang="en">
			<meta charset="utf-8">
			<meta name="viewport" content="width=device-width,initial-scale=1">
			<meta name="color-scheme" content="light dark">
			<title>Check for robots</title>
			<style>body { margin: 0; background: transparent }</style>
			<div id="check"></div>
			<script>
			const tell = (...message) => webkit.messageHandlers.robotCheck.postMessage(message)
			const failed = () => { tell("failed"); return true }
			const start = () => turnstile.render("#check", {
				sitekey: "\(key)", language: "en", appearance: "interaction-only", "feedback-enabled": false,
				retry: "never", "refresh-expired": "never", "refresh-timeout": "never",
				callback: token => tell("token", token),
				"before-interactive-callback": () => tell("needsPerson"),
				"error-callback": failed, "timeout-callback": failed, "unsupported-callback": failed,
			})
			</script>
			<script src="https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit" onload="start()" onerror="tell('noConnection')"></script>
			</html>
			"""
	}
}

/// Runs the check before a call that can send an email, so a stranger cannot use up the emails for everyone.
/// Most people see nothing.
@Observable final class RobotCheck: NSObject {
	/// Must be in the window while it runs, or iOS slows it down.
	private(set) var webView: WKWebView?
	/// Cloudflare is not sure, and shows a box to tap.
	private(set) var needsPerson = false

	@ObservationIgnored private var answer: CheckedContinuation<String, any Error>?
	@ObservationIgnored private var timer: Task<Void, Never>?

	/// Works for one call to the server, so each call needs a new one.
	func token(from page: RobotCheckPage, within limit: Duration = .seconds(30)) async throws -> String {
		cancel()
		let settings = WKWebViewConfiguration()
		// In memory only. Cookies and other data go away with the page.
		settings.websiteDataStore = .nonPersistent()
		settings.userContentController.add(self, name: "robotCheck")
		let webView = WKWebView(frame: .zero, configuration: settings)
		webView.uiDelegate = self
		self.webView = webView
		return try await withCheckedThrowingContinuation {
			answer = $0
			fail(after: limit)
			webView.loadHTMLString(page.html, baseURL: page.address)
		}
	}

	func cancel() { finish(.failure(CancellationError())) }

	private func fail(after limit: Duration) {
		timer?.cancel()
		timer = Task { [weak self] in
			try? await Task.sleep(for: limit)
			if !Task.isCancelled { self?.finish(.failure(ServerError.robotCheckFailed)) }
		}
	}

	private func finish(_ result: Result<String, any Error>) {
		timer?.cancel()
		// It holds this object, and this object holds the web view.
		webView?.configuration.userContentController.removeAllScriptMessageHandlers()
		webView = nil
		needsPerson = false
		answer?.resume(with: result)
		answer = nil
	}
}

extension RobotCheck: WKScriptMessageHandler {
	func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
		// Only our own page may answer, not a frame inside it.
		guard message.frameInfo.isMainFrame, let words = message.body as? [String] else { return }
		switch words.first {
		case "token" where words.count == 2: finish(.success(words[1]))
		case "needsPerson":
			needsPerson = true
			fail(after: .seconds(120))
		case "noConnection": finish(.failure(ServerError.noConnection))
		default: finish(.failure(ServerError.robotCheckFailed))
		}
	}
}

extension RobotCheck: WKUIDelegate {
	/// Cloudflare's links to its own policies open in the browser.
	func webView(
		_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
		for action: WKNavigationAction, windowFeatures: WKWindowFeatures
	) -> WKWebView? {
		if let url = action.request.url, url.scheme == "https" { UIApplication.shared.open(url) }
		return nil
	}
}
