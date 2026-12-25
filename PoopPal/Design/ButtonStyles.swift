import SwiftUI

struct MainButtonStyle: ButtonStyle {
	@Environment(\.isEnabled) private var isEnabled

	func makeBody(configuration: Configuration) -> some View {
		configuration.label
			.font(.cardTitle)
			.multilineTextAlignment(.center)
			.foregroundStyle(.onAction)
			.padding(.horizontal, 20)
			.padding(.vertical, 12)
			.frame(maxWidth: .infinity, minHeight: 60)
			.background(.action, in: .rect(cornerRadius: 30))
			.opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
	}
}

struct QuietButtonStyle: ButtonStyle {
	func makeBody(configuration: Configuration) -> some View {
		configuration.label
			.font(.cardTitle)
			.multilineTextAlignment(.center)
			.foregroundStyle(.action)
			.padding(.horizontal, 20)
			.padding(.vertical, 8)
			.frame(maxWidth: .infinity, minHeight: 48)
			.contentShape(.rect)
			.opacity(configuration.isPressed ? 0.6 : 1)
	}
}

/// The look of a tappable picture choice. The label decides its own layout and height.
struct PictureCardStyle: ButtonStyle {
	var isSelected = false
	var cornerRadius: CGFloat = 20

	func makeBody(configuration: Configuration) -> some View {
		configuration.label
			.font(.cardTitle)
			.foregroundStyle(.cocoa)
			.frame(maxWidth: .infinity, minHeight: 52)
			.background(isSelected || configuration.isPressed ? .actionSoft : .softCard, in: .rect(cornerRadius: cornerRadius))
			.overlay {
				if isSelected {
					RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(.action, lineWidth: 3)
				}
			}
			.contentShape(.rect(cornerRadius: cornerRadius))
	}
}

extension ButtonStyle where Self == MainButtonStyle {
	static var main: Self { Self() }
}

extension ButtonStyle where Self == QuietButtonStyle {
	static var quiet: Self { Self() }
}

extension ButtonStyle where Self == PictureCardStyle {
	static func pictureCard(isSelected: Bool = false, cornerRadius: CGFloat = 20) -> Self {
		Self(isSelected: isSelected, cornerRadius: cornerRadius)
	}
}

#Preview {
	VStack {
		Button("Yes, log it") {}.buttonStyle(.main)
		Button("Not yet") {}.buttonStyle(.quiet)
		Button("Soft card") {}.buttonStyle(.pictureCard())
		Button("Selected card") {}.buttonStyle(.pictureCard(isSelected: true))
	}
	.padding()
}

/// Shows only the icon. The frame is inside the label, because a frame around a button does not make it easier to tap.
struct TapTargetIconStyle: LabelStyle {
	func makeBody(configuration: Configuration) -> some View {
		configuration.icon
			.frame(width: 44, height: 44)
			.contentShape(.rect)
	}
}

extension LabelStyle where Self == TapTargetIconStyle {
	static var tapTargetIcon: TapTargetIconStyle { TapTargetIconStyle() }
}
