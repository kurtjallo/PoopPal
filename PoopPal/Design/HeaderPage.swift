import SwiftUI

/// The strong color at the top of a screen. It is the same in light and dark mode.
struct HeaderColor: Equatable {
	let color: Color
	/// The same color, darker. The tile wall mixes it in for its lines and floor.
	let shade: Color

	static let purple = HeaderColor(color: .headerPurple, shade: .headerPurpleShade)
	static let blue = HeaderColor(color: .headerBlue, shade: .headerBlueShade)
	static let yellow = HeaderColor(color: .headerYellow, shade: .headerYellowShade)
	static let teal = HeaderColor(color: .headerTeal, shade: .headerTealShade)
	/// For a screen with a health question or advice.
	static let calm = HeaderColor(color: .screen, shade: .screen)
}

struct HeaderSpace {
	let page: CGFloat
	/// What the content below the header leaves free.
	let free: CGFloat
}

/// A scrolling screen of a tab. Its header scrolls away, but its color stays behind the status bar.
struct HeaderPage<Header: View, Content: View>: View {
	let color: HeaderColor
	var hasTiles = false
	/// Gets the heights of the visible page.
	@ViewBuilder let header: (HeaderSpace) -> Header
	@ViewBuilder let content: Content

	@State private var isScrolled = false
	@State private var contentHeight: CGFloat = 220

	var body: some View {
		GeometryReader { space in
			ScrollView {
				VStack(spacing: 0) {
					header(HeaderSpace(page: space.size.height, free: space.size.height - contentHeight))
						.frame(maxWidth: .infinity, alignment: .leading)
						.background(alignment: .bottom) {
							HeaderBackground(color: color, hasTiles: hasTiles)
								.padding(.top, -600)
								.id(color.color)
								.transition(.opacity)
						}
					content
						.fixedSize(horizontal: false, vertical: true)
						.frame(maxWidth: .infinity, alignment: .leading)
						.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
				}
			}
			.scrollBounceBehavior(.basedOnSize)
			.onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 2 } action: { isScrolled = $1 }
			.overlay(alignment: .top) {
				Color.clear.frame(height: 0)
					.background(color.color, ignoresSafeAreaEdges: .top)
					.opacity(isScrolled ? 1 : 0)
			}
		}
		.background(.screen)
		.foregroundStyle(.cocoa)
		.toolbarVisibility(.hidden, for: .navigationBar)
	}
}

/// The name of a tab, on its color.
struct TabTitle: View {
	let title: String
	var color = Color.onHeader

	var body: some View {
		Text(title)
			.font(.largeHeader)
			.foregroundStyle(color)
			.lineLimit(1)
			.minimumScaleFactor(0.5)
			.accessibilityAddTraits(.isHeader)
			.padding(.horizontal, 24)
			.padding(.top, 8)
			.padding(.bottom, 14)
	}
}

struct HeaderBackground: View {
	let color: HeaderColor
	var hasTiles = false

	var body: some View {
		if hasTiles { TileWall(color: color) } else { color.color }
	}
}

/// The bathroom wall and floor of the brand, in the color of the header. It is drawn up from the floor.
private struct TileWall: View {
	let color: HeaderColor

	static let floor: CGFloat = 44
	private let tile: CGFloat = 104

	var body: some View {
		Canvas { context, size in
			let wallHeight = size.height - Self.floor
			context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(color.color.mix(with: color.shade, by: 0.22)))
			let columns = Int(size.width / tile) + 2
			let left = (size.width - Double(columns) * tile) / 2
			for row in 0...Int(wallHeight / tile) {
				for column in 0..<columns {
					let box = CGRect(
						x: left + Double(column) * tile, y: wallHeight - Double(row) * tile - tile * 0.7, width: tile, height: tile
					).insetBy(dx: 2.5, dy: 2.5)
					let shape = Path(roundedRect: box, cornerRadius: 11, style: .continuous)
					context.fill(shape, with: .color(color.color))
					context.stroke(shape, with: .color(color.color.mix(with: .white, by: 0.13)), lineWidth: 2)
				}
			}
			let floor = CGRect(x: 0, y: wallHeight, width: size.width, height: Self.floor)
			context.fill(Path(floor), with: .color(color.color.mix(with: color.shade, by: 0.45)))
			context.fill(Path(CGRect(x: 0, y: wallHeight, width: size.width, height: 6)), with: .color(color.color.mix(with: color.shade, by: 0.62)))
		}
		.accessibilityHidden(true)
	}
}

/// The capybara on the bathroom floor. What it says is the title of the screen.
struct MascotHeader: View {
	let mood: MascotView.Mood
	var words: String?
	/// Very large text can need more.
	let height: CGFloat

	@Environment(\.dynamicTypeSize) private var textSize

	/// The old picture and words go at once, so two of them never overlap.
	private let pop = AnyTransition.asymmetric(insertion: .scale(scale: 0.8, anchor: .bottom).combined(with: .opacity), removal: .identity)

	var body: some View {
		VStack(spacing: 10) {
			if let words {
				SpeechBubble(text: words, hasTail: MascotView.isShown(at: textSize))
					.id(words)
					.transition(pop)
			}
			MascotView(mood: mood)
				.frame(minHeight: 0, maxHeight: .infinity, alignment: .bottom)
				.padding(.horizontal, 20)
				.id(mood)
				.transition(pop)
		}
		.padding(.top, 12)
		.padding(.bottom, 14)
		.frame(maxWidth: .infinity)
		.frame(height: textSize.isAccessibilitySize ? nil : max(height, 280))
	}
}

/// White in both modes, like the toilet behind it.
private struct SpeechBubble: View {
	let text: String
	let hasTail: Bool

	var body: some View {
		Text(text)
			.font(.screenTitle)
			.foregroundStyle(.onHeader)
			.multilineTextAlignment(.center)
			.fixedSize(horizontal: false, vertical: true)
			.accessibilityAddTraits(.isHeader)
			.padding(.horizontal, 18)
			.padding(.vertical, 9)
			.background(.white, in: .rect(cornerRadius: 24, style: .continuous))
			.background {
				RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.onHeader.opacity(0.16)).offset(y: 5)
			}
			.overlay(alignment: .bottom) {
				if hasTail {
					BubbleTail().fill(.white).frame(width: 26, height: 16).offset(y: 15)
				}
			}
			.padding(.bottom, hasTail ? 15 : 5)
			.padding(.horizontal, 14)
	}
}

private struct BubbleTail: Shape {
	nonisolated func path(in box: CGRect) -> Path {
		Path { path in
			path.move(to: box.origin)
			path.addLine(to: CGPoint(x: box.maxX, y: box.minY))
			path.addQuadCurve(to: CGPoint(x: box.midX - 2, y: box.maxY - 2), control: CGPoint(x: box.midX + 3, y: box.maxY - 3))
			path.addQuadCurve(to: box.origin, control: CGPoint(x: box.midX - 5, y: box.maxY - 3))
		}
	}
}
