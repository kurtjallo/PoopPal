import AuthenticationServices
import SwiftUI

/// Every way to sign in, with the same size and the same colors, because no choice may look better than another.
struct SignInButtons: View {
	let choices: SignInChoices
	let onLogin: (Login) -> Void
	let onAppleFailure: (any Error) -> Void
	let onGoogle: (_ clientID: String) -> Void
	let onEmail: () -> Void

	@Environment(\.colorScheme) private var colorScheme
	@ScaledMetric(relativeTo: .title3) private var scaledHeight = 50
	@State private var nonce = Nonce()

	/// Any taller, and the words get too wide for a small iPhone.
	private var height: CGFloat { min(scaledHeight, 60) }
	private let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

	var body: some View {
		SignInWithAppleButton(.continue) { request in
			nonce = Nonce()
			request.prepareSignIn(nonce)
		} onCompletion: { result in
			switch result {
			case .success(let authorization):
				if let login = TokenLogin(authorization, nonce: nonce) {
					onLogin(.apple(login))
				} else {
					onAppleFailure(ServerError.unavailable)
				}
			case .failure(let error): onAppleFailure(error)
			}
		}
		.signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
		.id(colorScheme)
		.frame(height: height)
		.clipShape(shape)
		if let clientID = choices.googleClientID {
			button("Continue with Google", look: .google(colorScheme)) { onGoogle(clientID) } icon: {
				Image(.googleLogo).resizable().scaledToFit()
			}
		}
		if choices.hasEmail {
			button("Continue with email", look: .email(colorScheme), action: onEmail) {
				Image(systemName: "envelope.fill").resizable().scaledToFit()
			}
		}
	}

	private func button(
		_ title: String, look: Look, action: @escaping () -> Void, @ViewBuilder icon: () -> some View
	) -> some View {
		Button(action: action) {
			HStack(spacing: 12) {
				icon()
					.frame(width: height * 0.4, height: height * 0.4)
					.accessibilityHidden(true)
				Text(title)
					.font(look.font(height * 0.39))
					.lineLimit(1)
					.minimumScaleFactor(0.6)
			}
			.padding(.horizontal, 16)
			.frame(maxWidth: .infinity)
			.frame(height: height)
			.foregroundStyle(look.text)
			.background { shape.fill(look.face).strokeBorder(look.outline, lineWidth: 1) }
			.contentShape(shape)
		}
		.buttonStyle(.plain)
	}
}

/// Google fixes the colors and the typeface of its button: https://developers.google.com/identity/branding-guidelines
/// Its dark button goes on a light page here, because Apple's button is black there too.
private struct Look {
	let face: Color
	let text: Color
	let outline: Color
	let font: (CGFloat) -> Font

	static func google(_ scheme: ColorScheme) -> Look {
		let font = { Font.custom(Font.googleName, fixedSize: $0) }
		return scheme == .dark
			? Look(face: .white, text: Color(hex: 0x1F1F1F), outline: Color(hex: 0x747775), font: font)
			: Look(face: Color(hex: 0x131314), text: Color(hex: 0xE3E3E3), outline: Color(hex: 0x8E918F), font: font)
	}

	static func email(_ scheme: ColorScheme) -> Look {
		let font = { Font.system(size: $0, weight: .medium) }
		return scheme == .dark
			? Look(face: .white, text: .black, outline: .white, font: font)
			: Look(face: .black, text: .white, outline: .black, font: font)
	}
}

private extension Color {
	init(hex: UInt32) {
		self.init(red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
	}
}
