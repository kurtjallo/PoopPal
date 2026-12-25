import SwiftUI

/// Hides the app in the app switcher, because iOS saves a picture of the last screen there, and it can show your log.
/// This is a window of its own, so it also hides open sheets.
final class ScreenCover {
	private var window: UIWindow?

	func show() {
		guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
		let window = UIWindow(windowScene: scene)
		window.windowLevel = .alert + 1
		window.rootViewController = UIHostingController(rootView: Color.screen.ignoresSafeArea())
		window.isHidden = false
		self.window = window
	}

	func hide() { window = nil }
}
