import SwiftUI

/// The app's character. All of its drawing is in this file, so a new character replaces only this file.
/// VoiceOver skips it.
struct MascotView: View {
	enum Mood {
		case hello, happy
	}

	let mood: Mood

	private static let bounds = CGRect(x: 160, y: 160, width: 704, height: 680)

	var body: some View {
		Canvas { context, space in
			let factor = min(space.width / Self.bounds.width, space.height / Self.bounds.height)
			context.translateBy(x: space.width / 2, y: space.height / 2)
			context.scaleBy(x: factor, y: factor)
			context.translateBy(x: -Self.bounds.midX, y: -Self.bounds.midY)

			context.fill(Self.body, with: .color(.stoolBrown))
			context.stroke(Self.folds, with: .color(.black.opacity(0.3)), style: Self.line(26))
			switch mood {
			case .hello:
				context.fill(Self.eyes, with: .color(Self.cream))
				context.fill(Self.pupils, with: .color(Self.ink))
				context.stroke(Self.smile, with: .color(Self.cream), style: Self.line(30))
			case .happy:
				context.stroke(Self.closedEyes, with: .color(Self.cream), style: Self.line(30))
				context.fill(Self.laugh, with: .color(Self.cream))
			}
		}
		.aspectRatio(Self.bounds.size, contentMode: .fit)
		.accessibilityHidden(true)
	}

	private static let cream = Color(red: 1, green: 0.965, blue: 0.89)
	private static let ink = Color(red: 0.17, green: 0.08, blue: 0.04)

	private static func line(_ width: Double) -> StrokeStyle {
		StrokeStyle(lineWidth: width, lineCap: .round)
	}

	private static let body = Path { path in
		path.move(to: CGPoint(x: 356, y: 480))
		path.addCurve(to: CGPoint(x: 462, y: 308), control1: CGPoint(x: 318, y: 392), control2: CGPoint(x: 382, y: 338))
		path.addCurve(to: CGPoint(x: 520, y: 172), control1: CGPoint(x: 528, y: 283), control2: CGPoint(x: 548, y: 236))
		path.addCurve(to: CGPoint(x: 676, y: 430), control1: CGPoint(x: 640, y: 206), control2: CGPoint(x: 716, y: 318))
		path.addCurve(to: CGPoint(x: 648, y: 484), control1: CGPoint(x: 668, y: 456), control2: CGPoint(x: 656, y: 472))
		path.closeSubpath()
		path.addRoundedRect(in: CGRect(x: 262, y: 430, width: 500, height: 206), cornerSize: CGSize(width: 103, height: 103))
		path.addRoundedRect(in: CGRect(x: 172, y: 606, width: 680, height: 220), cornerSize: CGSize(width: 110, height: 110))
	}

	private static let folds = Path { path in
		path.move(to: CGPoint(x: 392, y: 452))
		path.addCurve(to: CGPoint(x: 652, y: 430), control1: CGPoint(x: 470, y: 482), control2: CGPoint(x: 580, y: 474))
		path.move(to: CGPoint(x: 300, y: 634))
		path.addCurve(to: CGPoint(x: 722, y: 622), control1: CGPoint(x: 420, y: 676), control2: CGPoint(x: 610, y: 674))
	}

	private static let eyes = Path { path in
		path.addEllipse(in: CGRect(x: 368, y: 484, width: 120, height: 128))
		path.addEllipse(in: CGRect(x: 536, y: 484, width: 120, height: 128))
	}

	private static let pupils = Path { path in
		path.addEllipse(in: CGRect(x: 413, y: 519, width: 66, height: 66))
		path.addEllipse(in: CGRect(x: 581, y: 519, width: 66, height: 66))
	}

	private static let smile = Path { path in
		path.move(to: CGPoint(x: 440, y: 722))
		path.addCurve(to: CGPoint(x: 584, y: 722), control1: CGPoint(x: 474, y: 774), control2: CGPoint(x: 550, y: 774))
	}

	private static let closedEyes = Path { path in
		path.move(to: CGPoint(x: 384, y: 568))
		path.addCurve(to: CGPoint(x: 472, y: 568), control1: CGPoint(x: 402, y: 522), control2: CGPoint(x: 454, y: 522))
		path.move(to: CGPoint(x: 552, y: 568))
		path.addCurve(to: CGPoint(x: 640, y: 568), control1: CGPoint(x: 570, y: 522), control2: CGPoint(x: 622, y: 522))
	}

	private static let laugh = Path { path in
		path.move(to: CGPoint(x: 424, y: 704))
		path.addLine(to: CGPoint(x: 600, y: 704))
		path.addCurve(to: CGPoint(x: 424, y: 704), control1: CGPoint(x: 600, y: 808), control2: CGPoint(x: 424, y: 808))
		path.closeSubpath()
	}
}

#Preview {
	HStack {
		MascotView(mood: .hello)
		MascotView(mood: .happy)
	}
	.padding()
}
