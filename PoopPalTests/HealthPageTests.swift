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
		try await Task.sleep(for: .seconds(0.5))
		let top = try page().contentOffset.y

		try page().setContentOffset(CGPoint(x: 0, y: top + 900), animated: false)
		try harmless()
		try await Task.sleep(for: .seconds(0.5))
		#expect(try page().contentOffset.y == top + 900)

		try change()
		try await Task.sleep(for: .seconds(0.5))
		#expect(try page().contentOffset.y == top)
	}

	/// The one in front. While a page changes, the old one can still be behind it.
	private func scrollView(in view: UIView) -> UIScrollView? {
		view as? UIScrollView ?? view.subviews.reversed().lazy.compactMap { scrollView(in: $0) }.first
	}
}
