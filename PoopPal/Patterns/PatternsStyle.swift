import SwiftUI

// Stand-ins until the shared style in `PoopPal/Design` is on `main`. Then delete this file and use
// `title`, `StoolShapeArt`, and the shared fonts and colors.

nonisolated extension StoolShape {
	var patternsName: String {
		switch self {
		case .pebbles: "Pebbles"
		case .lumpyLog: "Lumpy log"
		case .crackedLog: "Cracked log"
		case .smoothSnake: "Smooth snake"
		case .softBlobs: "Soft blobs"
		case .mushy: "Mushy"
		case .liquid: "Liquid"
		}
	}
}

nonisolated extension StoolSize {
	var patternsName: String { rawValue.capitalized }
}

nonisolated extension StoolColor {
	var patternsName: String { rawValue.capitalized }
}

struct SizeDot: View {
	let size: StoolSize

	private var diameter: Double {
		switch size {
		case .small: 16
		case .medium: 28
		case .large: 44
		}
	}

	var body: some View {
		Circle().fill(.brown).frame(width: diameter, height: diameter).frame(width: 44, height: 44)
	}
}

struct ColorDot: View {
	let color: StoolColor

	private var fill: Color {
		switch color {
		case .brown: Color(red: 0.48, green: 0.25, blue: 0.13)
		case .green: Color(red: 0.37, green: 0.5, blue: 0.18)
		case .yellow: Color(red: 0.85, green: 0.65, blue: 0.13)
		case .red: Color(red: 0.7, green: 0.2, blue: 0.17)
		case .black: Color(red: 0.15, green: 0.13, blue: 0.11)
		case .pale: Color(red: 0.85, green: 0.8, blue: 0.74)
		}
	}

	var body: some View {
		Circle().fill(fill).strokeBorder(.secondary, lineWidth: 1).frame(width: 44, height: 44)
	}
}
