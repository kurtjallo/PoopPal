import Foundation

/// The question to ask after a red or black log.
nonisolated enum ColorQuestion: Hashable, Sendable {
	case red, black

	/// `nil` when there is nothing to ask, or when the entry already holds an answer.
	init?(for entry: LogEntry) {
		guard let poop = entry.poop, poop.colorCause == nil, !entry.hasLoggedBloodSign else { return nil }
		switch poop.color {
		case .red: self = .red
		case .black: self = .black
		case .brown, .green, .yellow, .pale: return nil
		}
	}

	/// Warning signs come first, because the screen asks for the first answer that fits.
	var answers: [ColorAnswer] {
		switch self {
		case .red: [.blood, .food, .unknown]
		case .black: [.tarry, .medicine, .food, .unknown]
		}
	}
}

nonisolated enum ColorAnswer: Hashable, Sendable {
	case blood, tarry, food, medicine, unknown
}

nonisolated extension LogEntry {
	/// Adds the answer to a poop. It never removes a symptom that you logged.
	func answering(_ answer: ColorAnswer) -> LogEntry {
		guard var poop else { return self }
		var entry = self
		switch answer {
		case .blood:
			poop.colorCause = nil
			entry.symptoms.insert(.visibleBlood)
		case .tarry:
			poop.colorCause = nil
			entry.symptoms.insert(.tarry)
		case .food: poop.colorCause = .food
		case .medicine: poop.colorCause = .medicine
		case .unknown: poop.colorCause = .unknown
		}
		entry.kind = .poop(poop)
		return entry
	}
}
