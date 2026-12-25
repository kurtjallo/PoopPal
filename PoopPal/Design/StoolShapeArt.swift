import SwiftUI

extension StoolColor {
	var fill: Color {
		switch self {
		case .brown: .stoolBrown
		case .green: .stoolGreen
		case .yellow: .stoolYellow
		case .red: .stoolRed
		case .black: .stoolBlack
		case .pale: .stoolPale
		}
	}

	/// Black on a dark card and pale on a light card need an outline to be seen.
	fileprivate var edge: Color {
		switch self {
		case .black: .stoolBlackEdge
		case .pale: .stoolPaleEdge
		case .brown, .green, .yellow, .red: .clear
		}
	}

	fileprivate var crack: Color {
		self == .black ? .white.opacity(0.45) : .black.opacity(0.4)
	}
}

/// Draws one poop. It fills the space it gets, and a smaller `size` takes up less of that space.
/// VoiceOver skips it, so put the name next to it as text.
struct StoolShapeArt: View {
	let shape: StoolShape
	let size: StoolSize
	let color: StoolColor

	private static let canvas = CGSize(width: 96, height: 52)

	private var scale: Double {
		switch size {
		case .small: 0.45
		case .medium: 0.72
		case .large: 1
		}
	}

	var body: some View {
		Canvas { context, space in
			let factor = min(space.width / Self.canvas.width, space.height / Self.canvas.height) * scale
			context.translateBy(x: space.width / 2, y: space.height / 2)
			context.scaleBy(x: factor, y: factor)
			context.translateBy(x: -Self.canvas.width / 2, y: -Self.canvas.height / 2)

			let outline = shape.outline
			context.stroke(outline, with: .color(color.edge), lineWidth: 3)
			context.fill(outline, with: .color(color.fill))
			if shape == .crackedLog {
				context.stroke(
					StoolShape.cracks,
					with: .color(color.crack),
					style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round)
				)
			}
		}
		.aspectRatio(Self.canvas, contentMode: .fit)
		.accessibilityHidden(true)
	}
}

/// Paths in a space 96 wide and 52 high.
private extension StoolShape {
	var outline: Path {
		switch self {
		case .pebbles:
			Self.circles([(16, 34, 9), (36, 22, 8), (46, 40, 9), (62, 24, 9), (80, 38, 8)])
		case .lumpyLog:
			Self.circles([(18, 28, 13), (34, 24, 14), (50, 30, 14), (66, 24, 14), (80, 29, 12)])
		case .crackedLog:
			Path(roundedRect: CGRect(x: 5, y: 14, width: 86, height: 26), cornerRadius: 13)
		case .smoothSnake:
			Path { path in
				path.move(to: CGPoint(x: 10, y: 36))
				path.addCurve(48, 26, 24, 6, 38, 10)
				path.addCurve(86, 20, 58, 42, 72, 44)
			}
			.strokedPath(StrokeStyle(lineWidth: 17, lineCap: .round))
		case .softBlobs:
			Path { path in
				path.move(to: CGPoint(x: 6, y: 32))
				path.addCurve(30, 32, 6, 20, 30, 18)
				path.addCurve(6, 32, 30, 46, 6, 44)
				path.closeSubpath()
				path.move(to: CGPoint(x: 35, y: 22))
				path.addCurve(62, 23, 35, 8, 63, 10)
				path.addCurve(35, 22, 61, 36, 35, 36)
				path.closeSubpath()
				path.move(to: CGPoint(x: 60, y: 38))
				path.addCurve(90, 38, 61, 26, 91, 26)
				path.addCurve(60, 38, 89, 50, 59, 49)
				path.closeSubpath()
			}
		case .mushy:
			Path { path in
				path.move(to: CGPoint(x: 6, y: 40))
				path.addCurve(15, 26, 3, 32, 12, 31)
				path.addCurve(32, 17, 19, 19, 27, 23)
				path.addCurve(51, 15, 38, 10, 45, 16)
				path.addCurve(67, 23, 59, 13, 60, 21)
				path.addCurve(81, 32, 74, 24, 73, 31)
				path.addCurve(84, 45, 90, 34, 93, 44)
				path.addCurve(62, 45, 75, 47, 70, 42)
				path.addCurve(40, 45, 53, 48, 48, 43)
				path.addCurve(6, 40, 29, 48, 9, 49)
				path.closeSubpath()
			}
		case .liquid:
			Path { path in
				path.addEllipse(in: CGRect(x: 6, y: 29, width: 80, height: 18))
				path.addDrop(tip: CGPoint(x: 34, y: 6), center: CGPoint(x: 34, y: 20), radius: 7)
				path.addDrop(tip: CGPoint(x: 60, y: 12), center: CGPoint(x: 60, y: 23), radius: 5)
			}
		}
	}

	static let cracks = Path { path in
		path.addLines([CGPoint(x: 24, y: 14), CGPoint(x: 28, y: 23), CGPoint(x: 24, y: 28)])
		path.addLines([CGPoint(x: 46, y: 40), CGPoint(x: 43, y: 31), CGPoint(x: 48, y: 25)])
		path.addLines([CGPoint(x: 66, y: 14), CGPoint(x: 69, y: 22), CGPoint(x: 64, y: 28)])
	}

	static func circles(_ circles: [(x: Double, y: Double, radius: Double)]) -> Path {
		Path { path in
			for circle in circles {
				path.addEllipse(in: CGRect(
					x: circle.x - circle.radius,
					y: circle.y - circle.radius,
					width: circle.radius * 2,
					height: circle.radius * 2
				))
			}
		}
	}
}

private extension Path {
	/// The end point first, then the two control points.
	mutating func addCurve(_ x: Double, _ y: Double, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
		addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
	}

	mutating func addDrop(tip: CGPoint, center: CGPoint, radius: Double) {
		let shoulder = center.y - radius * 0.6
		move(to: tip)
		addCurve(center.x + radius, center.y, tip.x + radius * 0.7, shoulder - radius * 0.3, center.x + radius, shoulder)
		addArc(center: center, radius: radius, startAngle: .zero, endAngle: .degrees(180), clockwise: false)
		addCurve(tip.x, tip.y, center.x - radius, shoulder, tip.x - radius * 0.7, shoulder - radius * 0.3)
		closeSubpath()
	}
}

#Preview {
	ScrollView {
		Grid {
			ForEach(StoolColor.allCases, id: \.self) { color in
				GridRow {
					ForEach(StoolShape.allCases, id: \.self) { shape in
						StoolShapeArt(shape: shape, size: .large, color: color)
					}
				}
			}
		}
		.padding()
	}
	.background(.softCard)
}
