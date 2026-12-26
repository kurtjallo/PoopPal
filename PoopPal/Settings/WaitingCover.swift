import SwiftUI
import WebKit

/// Covers a page while the app waits for the server. It shows the check for robots only if a person must tap it.
struct WaitingCover: View {
	let check: RobotCheck
	@AccessibilityFocusState private var isTitleFocused: Bool

	var body: some View {
		ZStack {
			if !check.needsPerson { ProgressView().controlSize(.large) }
			if let webView = check.webView {
				VStack(spacing: 12) {
					Text("Tap the box to continue")
						.font(.cardTitle)
						.multilineTextAlignment(.center)
						.accessibilityFocused($isTitleFocused)
					// Cloudflare fixes this size.
					WebPage(webView: webView).id(ObjectIdentifier(webView)).frame(width: 300, height: 65)
					Button("Cancel", action: check.cancel).buttonStyle(.quiet(.action))
				}
				.frame(width: 300)
				.padding(.horizontal, 10)
				.padding(.vertical, 16)
				.foregroundStyle(.cocoa)
				.chunky(.card)
				.accessibilityElement(children: .contain)
				.accessibilityAddTraits(.isModal)
				.accessibilityHidden(!check.needsPerson)
				.opacity(check.needsPerson ? 1 : 0)
				.allowsHitTesting(check.needsPerson)
				.onChange(of: check.needsPerson) { isTitleFocused = check.needsPerson }
			}
		}
	}
}

private struct WebPage: UIViewRepresentable {
	let webView: WKWebView

	func makeUIView(context: Context) -> WKWebView {
		webView.isOpaque = false
		webView.backgroundColor = .clear
		webView.scrollView.isScrollEnabled = false
		return webView
	}

	func updateUIView(_ webView: WKWebView, context: Context) {}
}
