import Foundation

/// One thing you logged: a poop, or a check-in that has symptoms only.
/// Raw values match the enums in `supabase/migrations/`.
nonisolated struct LogEntry: Identifiable, Hashable, Codable, Sendable {
	enum Kind: Hashable, Codable, Sendable {
		case poop(Poop)
		case checkIn
	}

	let id: UUID
	var kind: Kind
	var occurredAt: Date
	/// The calendar day where you were. It does not change when you travel.
	var localDay: LocalDay
	var symptoms: Set<Symptom>
	/// You turned on "On my period". It never changes a health message, and friends never see it.
	var isOnPeriod: Bool

	init(
		id: UUID = UUID(),
		kind: Kind,
		occurredAt: Date,
		timeZone: TimeZone = .current,
		symptoms: Set<Symptom> = [],
		isOnPeriod: Bool = false
	) {
		self.id = id
		self.kind = kind
		self.occurredAt = occurredAt
		self.localDay = LocalDay(occurredAt, in: timeZone)
		self.symptoms = symptoms
		self.isOnPeriod = isOnPeriod
	}

	var poop: Poop? {
		if case .poop(let poop) = kind { poop } else { nil }
	}
}

nonisolated struct Poop: Hashable, Codable, Sendable {
	var shape: StoolShape
	var size: StoolSize
	/// A cause explains one color, so a new color needs a new answer.
	var color: StoolColor {
		didSet {
			if color != oldValue { colorCause = nil }
		}
	}
	/// Your answer about a red or black color. `nil` means not answered yet.
	var colorCause: ColorCause?
}

/// Types 1 to 7 of the Bristol Stool Chart.
nonisolated enum StoolShape: Int, CaseIterable, Codable, Sendable {
	case pebbles = 1, lumpyLog, crackedLog, smoothSnake, softBlobs, mushy, liquid
}

nonisolated enum StoolSize: String, CaseIterable, Codable, Sendable {
	case small, medium, large
}

nonisolated enum StoolColor: String, CaseIterable, Codable, Sendable {
	case brown, green, yellow, red, black, pale
}

nonisolated enum ColorCause: String, CaseIterable, Codable, Sendable {
	case food, medicine
	/// You answered "I don't know". This is not an explanation, so the health rules still warn.
	case unknown
}

nonisolated enum Symptom: String, CaseIterable, Codable, Sendable {
	case straining, unfinished, tarry, fever, vomiting, dehydration, faint, confusion
	case visibleBlood = "visible_blood"
	case mildPain = "mild_pain"
	case severePain = "severe_pain"
	case highFever = "high_fever"
	case cannotPassGas = "cannot_pass_gas"
	case lowerBackPain = "lower_back_pain"
	case weightLoss = "weight_loss"
}
