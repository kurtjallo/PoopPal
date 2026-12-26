import SwiftUI
import Testing
import UIKit
@testable import PoopPal

@MainActor struct HealthPageTests {
	@Observable final class Log {
		var entry = LogEntry(
			kind: .poop(Poop(shape: .mushy, size: .medium, color: .black, colorCause: .unknown)), occurredAt: .now - 600
		)
	}

	private struct ResultPage: View {
		@Bindable var log: Log

		var body: some View {
			DonePage(entry: $log.entry, isEditing: false, followUp: followUp, changeTime: { _ in }, changeCheckIn: {}, close: {})
		}

		private func followUp(_ entry: Binding<LogEntry>) -> AnyView? {
			let health = checkHealth([entry.wrappedValue], now: .now, timeZone: .current)
			return AnyView(CalmResult(advice: health.advice, question: ColorQuestion(for: entry.wrappedValue)) { _ in })
		}
	}

	@Test func `the page after a log goes to its top when the health cards change, and only then`() async throws {
		let log = Log()
		try await expectTop(of: ResultPage(log: log)) {
			log.entry.occurredAt -= 60
			log.entry.symptoms = [.straining]
		} after: {
			log.entry.symptoms = [.faint]
		}
	}

	@Test func `Home goes to its top when the health cards change, and only then`() async throws {
		let store = try EntryStore.inMemory()
		var entry = LogEntry(kind: .poop(Poop(shape: .smoothSnake, size: .medium, color: .black)), occurredAt: .now)
		try store.save(entry)
		try await expectTop(of: HomeView().environment(store).environment(LoggedEveryPoopAnswer())) {
			entry.symptoms = [.straining]
			try store.save(entry)
		} after: {
			try store.save(entry.answering(.unknown))
		}
	}

	private func expectTop(of screen: some View, notAfter harmless: () throws -> Void, after change: () throws -> Void) async throws {
		let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
		let window = UIWindow(windowScene: scene)
		window.rootViewController = UIHostingController(rootView: screen.dynamicTypeSize(.accessibility5))
		window.makeKeyAndVisible()
		defer { window.isHidden = true }
		func page() throws -> UIScrollView { try #require(scrollView(in: window)) }
		try await until { scrollView(in: window).map { $0.contentSize.height > $0.bounds.height + 900 } ?? false }
		let top = try -page().adjustedContentInset.top

		// The page goes to its top once when it opens, and a slow Mac can take a while for that. After it, the page stays where it is put.
		try await until {
			let place = CGPoint(x: 0, y: top + 900)
			scrollView(in: window)?.setContentOffset(place, animated: false)
			try await Task.sleep(for: .seconds(0.5))
			return scrollView(in: window)?.contentOffset == place
		}
		try harmless()
		try await Task.sleep(for: .seconds(0.5))
		#expect(try page().contentOffset.y == top + 900)

		try change()
		try await until { scrollView(in: window)?.contentOffset.y == top }
		#expect(try page().contentOffset.y == top)
	}

	/// Gives up after 20 seconds, and the next check then says what is wrong.
	private func until(_ isDone: () async throws -> Bool) async throws {
		let end = ContinuousClock.now + .seconds(20)
		while try await !isDone(), .now < end { try await Task.sleep(for: .milliseconds(50)) }
	}

	/// The one in front. While a page changes, the old one can still be behind it.
	private func scrollView(in view: UIView) -> UIScrollView? {
		view as? UIScrollView ?? view.subviews.reversed().lazy.compactMap { scrollView(in: $0) }.first
	}
}
