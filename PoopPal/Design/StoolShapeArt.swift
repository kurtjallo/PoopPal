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

	fileprivate var shade: Color { fill.mix(with: .black, by: 0.27) }

	fileprivate var shine: Color { fill.mix(with: .white, by: self == .black ? 0.35 : 0.2) }
}

/// Draws one poop with a dark lower edge and a highlight. It fills the space it gets, and a smaller `size` takes up less of that space.
/// VoiceOver skips it, so put the name next to it as text.
struct StoolShapeArt: View {
	let shape: StoolShape
	let size: StoolSize
	let color: StoolColor

	private static let canvas = CGSize(width: 96, height: 52)
	/// How far the dark edge shows under the poop.
	private static let depth = 4.0

	private var scale: Double {
		switch size {
		case .small: 0.6
		case .medium: 0.8
		case .large: 1
		}
	}

	var body: some View {
		Canvas { context, space in
			let factor = min(space.width / Self.canvas.width, space.height / Self.canvas.height) * scale
			context.translateBy(x: space.width / 2, y: space.height / 2)
			context.scaleBy(x: factor, y: factor)
			context.translateBy(x: -Self.canvas.width / 2, y: -Self.canvas.height / 2)

			let face = shape.outline
			let edge = face.offsetBy(dx: 0, dy: Self.depth)
			let line = StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
			context.stroke(edge, with: .color(color.edge), lineWidth: 3)
			context.stroke(face, with: .color(color.edge), lineWidth: 3)
			context.fill(edge, with: .color(color.shade))
			context.fill(face, with: .color(color.fill))
			context.stroke(shape.highlight, with: .color(color.shine), style: line)
			if shape == .crackedLog { context.stroke(StoolShape.cracks, with: .color(color.shade), style: line) }
		}
		.aspectRatio(Self.canvas, contentMode: .fit)
		.accessibilityHidden(true)
	}
}

/// The small poop that marks a day in the calendar.
struct PoopSwirl: View {
	var body: some View {
		Canvas { context, size in
			context.scaleBy(x: size.width / 24, y: size.height / 22)
			context.fill(Self.outline, with: .color(.stoolBrown))
			let shine = Path { path in
				path.move(to: CGPoint(x: 7.5, y: 11.5))
				path.addQuadCurve(to: CGPoint(x: 10, y: 9.5), control: CGPoint(x: 8, y: 9.8))
				path.move(to: CGPoint(x: 4, y: 17.5))
				path.addQuadCurve(to: CGPoint(x: 6.5, y: 16), control: CGPoint(x: 4.5, y: 16))
			}
			context.stroke(shine, with: .color(StoolColor.brown.shine), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
		}
		.frame(width: 26, height: 24)
		.accessibilityHidden(true)
	}

	/// In a space 24 wide and 22 high.
	static let outline = Path { path in
		path.move(to: CGPoint(x: 3, y: 21))
		path.addQuadCurve(to: CGPoint(x: 1, y: 17), control: CGPoint(x: 0, y: 20))
		path.addQuadCurve(to: CGPoint(x: 5, y: 14), control: CGPoint(x: 2, y: 14))
		path.addQuadCurve(to: CGPoint(x: 9, y: 8), control: CGPoint(x: 3, y: 9))
		path.addQuadCurve(to: CGPoint(x: 12, y: 1), control: CGPoint(x: 14, y: 7))
		path.addQuadCurve(to: CGPoint(x: 17, y: 8), control: CGPoint(x: 18, y: 3))
		path.addQuadCurve(to: CGPoint(x: 19, y: 14), control: CGPoint(x: 21, y: 9))
		path.addQuadCurve(to: CGPoint(x: 23, y: 17.5), control: CGPoint(x: 23, y: 14))
		path.addQuadCurve(to: CGPoint(x: 20, y: 21), control: CGPoint(x: 23, y: 21))
		path.closeSubpath()
	}
}

/// Paths in a space 96 wide and 52 high.
private extension StoolShape {
	var outline: Path {
		switch self {
		case .pebbles:
			Self.circles([(17, 34, 10), (38, 19, 10), (49, 39, 9), (66, 22, 10), (82, 37, 9)])
		case .lumpyLog:
			Self.circles([(19, 27, 14), (35, 23, 15), (51, 29, 15), (67, 23, 15), (80, 28, 13)])
		case .crackedLog:
			Path(roundedRect: CGRect(x: 5, y: 11, width: 86, height: 30), cornerRadius: 15)
		case .smoothSnake:
			Path { path in
				path.move(to: CGPoint(x: 12, y: 35))
				path.addCurve(49, 25, 26, 4, 40, 9)
				path.addCurve(85, 18, 58, 41, 72, 42)
			}
			.strokedPath(StrokeStyle(lineWidth: 19, lineCap: .round))
		case .softBlobs:
			Path { path in
				path.addEllipse(in: CGRect(x: 5, y: 21, width: 30, height: 22))
				path.addEllipse(in: CGRect(x: 33, y: 7, width: 32, height: 22))
				path.addEllipse(in: CGRect(x: 61, y: 24, width: 30, height: 20))
			}
		case .mushy:
			Path { path in
				path.move(to: CGPoint(x: 6, y: 40))
				path.addCurve(15, 25, 3, 31, 12, 30)
				path.addCurve(32, 15, 19, 17, 27, 21)
				path.addCurve(51, 12, 38, 7, 45, 13)
				path.addCurve(67, 21, 59, 10, 60, 19)
				path.addCurve(81, 31, 74, 22, 73, 30)
				path.addCurve(84, 45, 90, 33, 93, 44)
				path.addLine(to: CGPoint(x: 12, y: 45))
				path.addCurve(6, 40, 9, 45, 7, 43)
				path.closeSubpath()
			}
		case .liquid:
			Path { path in
				path.addEllipse(in: CGRect(x: 5, y: 28, width: 84, height: 20))
				path.addDrop(tip: CGPoint(x: 34, y: 1), center: CGPoint(x: 34, y: 16), radius: 8)
				path.addDrop(tip: CGPoint(x: 61, y: 8), center: CGPoint(x: 61, y: 19), radius: 6)
			}
		}
	}

	var highlight: Path {
		let arcs: [(start: CGPoint, bend: CGPoint, end: CGPoint)] = switch self {
		case .pebbles: [arc(12, 31, 3), arc(33, 16, 3), arc(45, 36, 3), arc(61, 19, 3), arc(78, 34, 3)]
		case .lumpyLog: [arc(12, 21, 7), arc(30, 14, 8), arc(62, 14, 8)]
		case .crackedLog: [arc(16, 19, 17, rise: 0)]
		case .smoothSnake: [(CGPoint(x: 16, y: 27), CGPoint(x: 23, y: 16), CGPoint(x: 29, y: 15))]
		case .softBlobs: [arc(12, 28, 7), arc(41, 14, 7), arc(69, 30, 6)]
		case .mushy: [arc(22, 25, 8), arc(46, 18, 7)]
		case .liquid: [arc(22, 36, 16)]
		}
		return Path { path in
			for arc in arcs {
				path.move(to: arc.start)
				path.addQuadCurve(to: arc.end, control: arc.bend)
			}
		}
	}

	private func arc(_ x: Double, _ y: Double, _ width: Double, rise: Double = 3) -> (start: CGPoint, bend: CGPoint, end: CGPoint) {
		(CGPoint(x: x, y: y), CGPoint(x: x + width * 0.4, y: y - rise), CGPoint(x: x + width, y: y - rise))
	}

	static let cracks = Path { path in
		path.addLines([CGPoint(x: 44, y: 13), CGPoint(x: 49, y: 20), CGPoint(x: 44, y: 26)])
		path.addLines([CGPoint(x: 66, y: 39), CGPoint(x: 62, y: 32), CGPoint(x: 68, y: 25)])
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
	.background(.card)
}
