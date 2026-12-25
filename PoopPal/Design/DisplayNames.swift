nonisolated extension StoolShape {
	var title: String {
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

	/// What the picture shows, for people who cannot see it.
	var pictureDescription: String {
		switch self {
		case .pebbles: "Separate hard lumps"
		case .lumpyLog: "Sausage shape, hard and lumpy"
		case .crackedLog: "Sausage shape with surface cracks"
		case .smoothSnake: "Smooth and soft"
		case .softBlobs: "Soft pieces with clear edges"
		case .mushy: "Fluffy pieces with ragged edges"
		case .liquid: "Watery, with no solid pieces"
		}
	}
}

nonisolated extension StoolSize {
	var title: String {
		switch self {
		case .small: "Small"
		case .medium: "Medium"
		case .large: "Large"
		}
	}
}

nonisolated extension StoolColor {
	var title: String {
		switch self {
		case .brown: "Brown"
		case .green: "Green"
		case .yellow: "Yellow"
		case .red: "Red"
		case .black: "Black"
		case .pale: "Pale"
		}
	}
}

nonisolated extension Symptom {
	var title: String {
		switch self {
		case .straining: "Straining"
		case .unfinished: "Feels unfinished"
		case .tarry: "Tar-like poop"
		case .fever: "Fever"
		case .vomiting: "Vomiting"
		case .dehydration: "Dehydration"
		case .faint: "Feeling faint"
		case .confusion: "Confusion"
		case .visibleBlood: "Visible blood"
		case .mildPain: "Mild pain"
		case .severePain: "Severe pain"
		case .highFever: "High fever"
		case .cannotPassGas: "Cannot pass gas"
		case .lowerBackPain: "Lower back pain"
		case .weightLoss: "Weight loss"
		}
	}
}
