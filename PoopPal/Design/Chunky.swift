import SwiftUI

/// The colors of a raised shape: its face, its outline, and the solid edge under it.
struct ChunkyLook {
	var face: Color
	var outline: Color
	var edge: Color
	var depth: CGFloat = 4

	static let card = ChunkyLook(face: .card, outline: .line, edge: .line)
	static let selected = ChunkyLook(face: .actionSoft, outline: .actionSoftEdge, edge: .actionSoftEdge)
	static let sun = ChunkyLook(face: .sunSoft, outline: .sunSoftEdge, edge: .sunSoftEdge)
	static let advice = ChunkyLook(face: .adviceSoft, outline: .adviceEdge, edge: .adviceEdge)
	/// For a card on the yellow "Logged!" screen.
	static let onYellow = ChunkyLook(face: .card, outline: .clear, edge: .headerYellowEdge, depth: 5)
	static let action = ChunkyLook(face: .actionFill, outline: .clear, edge: .actionEdge, depth: 6)
	static let disabled = ChunkyLook(face: .line, outline: .clear, edge: .line, depth: 6)
}

extension View {
	/// Puts the view on a raised shape. While pressed, the face moves down onto its edge.
	func chunky(_ look: ChunkyLook, radius: CGFloat = 22, isPressed: Bool = false) -> some View {
		let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
		return background { shape.fill(look.face).strokeBorder(look.outline, lineWidth: 2.5) }
			.offset(y: isPressed ? look.depth : 0)
			.background { shape.fill(look.edge).offset(y: look.depth) }
			.padding(.bottom, look.depth)
			.contentShape(shape)
	}
}

private struct ChunkyButtonStyle: ButtonStyle {
	var look: ChunkyLook
	var radius: CGFloat

	@Environment(\.isEnabled) private var isEnabled
	@Environment(\.accessibilityReduceMotion) private var reduceMotion

	func makeBody(configuration: Configuration) -> some View {
		configuration.label
			.chunky(isEnabled || look.edge != ChunkyLook.action.edge ? look : .disabled, radius: radius, isPressed: configuration.isPressed)
			.animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: configuration.isPressed)
			.sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, isPressed in isPressed }
	}
}

/// The one main action of a screen.
struct MainButtonStyle: PrimitiveButtonStyle {
	@Environment(\.isEnabled) private var isEnabled

	func makeBody(configuration: Configuration) -> some View {
		Button(role: configuration.role, action: configuration.trigger) {
			configuration.label
				.font(.button)
				.multilineTextAlignment(.center)
				.foregroundStyle(isEnabled ? .onAction : .mutedText)
				.padding(.horizontal, 20)
				.padding(.vertical, 12)
				.frame(maxWidth: .infinity, minHeight: 60)
		}
		.buttonStyle(ChunkyButtonStyle(look: .action, radius: 20))
	}
}

/// The second choice next to a main button.
struct OutlineButtonStyle: PrimitiveButtonStyle {
	func makeBody(configuration: Configuration) -> some View {
		Button(role: configuration.role, action: configuration.trigger) {
			configuration.label
				.font(.button)
				.multilineTextAlignment(.center)
				.foregroundStyle(.action)
				.padding(.horizontal, 20)
				.padding(.vertical, 12)
				.frame(maxWidth: .infinity, minHeight: 56)
		}
		.buttonStyle(ChunkyButtonStyle(look: .card, radius: 20))
	}
}

/// Text only, for something that few people need.
struct QuietButtonStyle: ButtonStyle {
	var color: Color

	func makeBody(configuration: Configuration) -> some View {
		configuration.label
			.font(.reading.weight(.heavy))
			.multilineTextAlignment(.center)
			.foregroundStyle(color)
			.padding(.horizontal, 20)
			.padding(.vertical, 8)
			.frame(maxWidth: .infinity, minHeight: 44)
			.contentShape(.rect)
			.opacity(configuration.isPressed ? 0.6 : 1)
	}
}

/// A card that you can tap. The label decides its own layout and height.
struct CardButtonStyle: PrimitiveButtonStyle {
	var look = ChunkyLook.card
	var isSelected = false

	func makeBody(configuration: Configuration) -> some View {
		Button(role: configuration.role, action: configuration.trigger) {
			configuration.label
				.font(.cardTitle)
				.foregroundStyle(isSelected ? .action : .cocoa)
				.frame(maxWidth: .infinity, minHeight: 52)
		}
		.buttonStyle(ChunkyButtonStyle(look: isSelected ? .selected : look, radius: 22))
	}
}

extension PrimitiveButtonStyle where Self == MainButtonStyle {
	static var main: Self { Self() }
}

extension PrimitiveButtonStyle where Self == OutlineButtonStyle {
	static var outline: Self { Self() }
}

extension ButtonStyle where Self == QuietButtonStyle {
	static var quiet: Self { Self(color: .mutedText) }
	static func quiet(_ color: Color) -> Self { Self(color: color) }
}

extension PrimitiveButtonStyle where Self == CardButtonStyle {
	static func card(_ look: ChunkyLook = .card, isSelected: Bool = false) -> Self { Self(look: look, isSelected: isSelected) }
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

#Preview {
	VStack(spacing: 14) {
		Button("Yes, log it!") {}.buttonStyle(.main)
		Button("Save check-in") {}.buttonStyle(.main).disabled(true)
		Button("Not yet") {}.buttonStyle(.outline)
		Button("Log symptoms only") {}.buttonStyle(.quiet)
		Button("Card") {}.buttonStyle(.card())
		Button("Selected card") {}.buttonStyle(.card(isSelected: true))
	}
	.padding()
}
