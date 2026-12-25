import SwiftUI
import Testing
import UIKit
@testable import PoopPal

@MainActor struct InviteScreenTests {
	/// The list of friends is still loading right after the sign-in. The invite must not close then.
	@Test func `the invite stays open when you sign in from it`() async throws {
		try showButtonsToTests()
		let server = FakeServer()
		let account = Account(store: try .inMemory(), server: server)
		let friends = Friends(account: account, server: server, links: InviteLinks(domain: nil))
		let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
		let window = UIWindow(windowScene: scene)
		let screen = UIHostingController(rootView: NavigationStack { FriendsView() }.environment(friends))
		window.rootViewController = screen
		window.makeKeyAndVisible()
		defer { window.isHidden = true }

		try await wait { button("Invite a friend", in: window) != nil }
		_ = button("Invite a friend", in: window)?.accessibilityActivate()
		try await wait { screen.presentedViewController?.isBeingPresented == false }

		try await account.signIn(with: .apple(TokenLogin(idToken: "Alex", nonce: "n", name: "Alex")))
		if case .name = account.question { try await account.answerName("Alex") }
		#expect(friends.owner != nil && friends.list == nil)
		try await Task.sleep(for: .seconds(1.5))
		#expect(screen.presentedViewController?.isBeingDismissed == false)

		await friends.refresh()
		try await Task.sleep(for: .seconds(1))
		#expect(friends.list != nil)
		#expect(screen.presentedViewController?.isBeingDismissed == false)
	}

	/// SwiftUI describes its buttons only while an accessibility tool or a UI test is running.
	private func showButtonsToTests() throws {
		let library = try #require(dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW))
		let function = try #require(dlsym(library, "_AXSSetAutomationEnabled"))
		unsafeBitCast(function, to: (@convention(c) (Int32) -> Void).self)(1)
	}

	private func wait(until isReady: () -> Bool) async throws {
		for _ in 0..<100 where !isReady() { try await Task.sleep(for: .milliseconds(100)) }
		try #require(isReady())
	}

	private func button(_ label: String, in element: NSObject) -> NSObject? {
		if element.accessibilityLabel == label, element.accessibilityTraits.contains(.button) { return element }
		let count = element.accessibilityElementCount()
		let elements = count == NSNotFound ? [] : (0..<count).compactMap { element.accessibilityElement(at: $0) as? NSObject }
		let children = elements + ((element as? UIView)?.subviews ?? [])
		return children.lazy.compactMap { button(label, in: $0) }.first
	}
}
