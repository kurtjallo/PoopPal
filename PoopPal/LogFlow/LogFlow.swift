import Foundation

/// The answers and the current screen while someone logs a poop or a check-in.
nonisolated struct LogFlow {
	enum Step: Hashable {
		case shape, size, color
		case checkIn
		case notSaved(LogEntry)
		case done(LogEntry)
	}

	enum Start {
		case poop, checkIn
		case editing(LogEntry)
	}

	typealias Save = (LogEntry) throws -> Void

	private(set) var step: Step
	private(set) var shape: StoolShape?
	private(set) var size: StoolSize?
	private(set) var color: StoolColor?
	/// The last entry we tried to save, or the entry being edited. Later changes keep its id.
	private(set) var entry: LogEntry?
	/// What storage holds now. It differs from `entry` after a failed save.
	private(set) var savedEntry: LogEntry?
	private(set) var failedSaves = 0
	let isEditing: Bool
	/// When a new log happened. `nil` means the moment you save it.
	private let newLogTime: Date?

	init(_ start: Start, at time: Date? = nil) {
		newLogTime = time
		switch start {
		case .poop:
			step = .shape
			isEditing = false
		case .checkIn:
			step = .checkIn
			isEditing = false
		case .editing(let entry):
			step = entry.poop == nil ? .checkIn : .shape
			isEditing = true
			self.entry = entry
			savedEntry = entry
			shape = entry.poop?.shape
			size = entry.poop?.size
			color = entry.poop?.color
		}
	}

	mutating func choose(_ shape: StoolShape) {
		self.shape = shape
		step = .size
	}

	mutating func choose(_ size: StoolSize) {
		self.size = size
		step = .color
	}

	mutating func choose(_ color: StoolColor, now: Date = .now, timeZone: TimeZone = .current, save: Save) {
		guard let shape, let size else { return }
		self.color = color
		var poop = Poop(shape: shape, size: size, color: color)
		let sameColor = [entry, savedEntry].compactMap { $0?.poop }.first { $0.color == color }
		poop.colorCause = sameColor?.colorCause
		var entry = entry ?? LogEntry(kind: .poop(poop), occurredAt: min(newLogTime ?? now, now), timeZone: timeZone)
		entry.kind = .poop(poop)
		store(entry, save: save)
	}

	mutating func checkIn(_ symptoms: Set<Symptom>, now: Date = .now, timeZone: TimeZone = .current, save: Save) {
		var entry = entry ?? LogEntry(kind: .checkIn, occurredAt: min(newLogTime ?? now, now), timeZone: timeZone)
		entry.symptoms = symptoms
		store(entry, save: save)
	}

	mutating func changeTime(to date: Date, now: Date = .now, timeZone: TimeZone = .current, save: Save) {
		guard var entry, date != entry.occurredAt else { return }
		entry.occurredAt = min(date, now)
		entry.localDay = LocalDay(entry.occurredAt, in: timeZone)
		store(entry, save: save)
	}

	mutating func store(_ entry: LogEntry, save: Save) {
		self.entry = entry
		do {
			try save(entry)
			savedEntry = entry
			failedSaves = 0
			step = .done(entry)
		} catch {
			failedSaves += 1
			step = .notSaved(entry)
		}
	}

	var previousStep: Step? {
		switch step {
		case .shape, .checkIn: nil
		case .size: .shape
		case .color: .size
		case .notSaved(let entry), .done(let entry): entry.poop == nil ? .checkIn : .color
		}
	}

	mutating func goBack() {
		if let previousStep { step = previousStep }
	}

	/// Which of the three questions is on screen, starting at 1.
	var questionNumber: Int? {
		switch step {
		case .shape: 1
		case .size: 2
		case .color: 3
		case .checkIn, .notSaved, .done: nil
		}
	}
}
