@preconcurrency import DeclaredAgeRange // its types do not say yet that they are safe to pass between threads
import UIKit

/// What Apple says about the person's age. The app asks only where a law tells apps to check it, such as in Texas.
/// The answer stays on this phone, and the app keeps only the age group.
nonisolated enum AgeCheck: Equatable {
	/// The lowest age in the range. Apple can use other ranges than the app asked for.
	case age(from: Int?)
	/// The person chose not to share their age range.
	case notShared
	/// Apple could not be reached.
	case noAnswer
	/// No law asks for it here, so the person's own answer counts.
	case notNeeded

	/// What Apple said last. The app keeps it, so that a lost connection cannot undo it.
	enum Said: String {
		case adult, teen
		/// The person was too young, or did not share the age range.
		case refused
	}

	enum Result: Equatable {
		case open(AgeGroup)
		case tooYoung, notShared
	}

	/// If the two answers differ, the younger one counts.
	func result(for answer: AgeGroup, before: Said?) -> Result {
		switch self {
		case .age(let lowest):
			guard let lowest, lowest >= 13 else { return .tooYoung }
			return .open(lowest >= 18 ? answer : .teen)
		case .notShared: return .notShared
		case .notNeeded: return .open(answer)
		case .noAnswer:
			return switch before {
			case .refused: .notShared
			case .teen: .open(.teen)
			// Nobody must be locked out because Apple cannot be reached.
			case .adult, nil: .open(answer)
			}
		}
	}

	func said(before: Said?) -> Said? {
		switch self {
		case .age(let lowest): (lowest ?? 0) >= 18 ? .adult : (lowest ?? 0) >= 13 ? .teen : .refused
		case .notShared: .refused
		case .noAnswer: before
		case .notNeeded: nil
		}
	}

	@MainActor static func ask() async -> AgeCheck {
		guard #available(iOS 26.2, *) else { return .notNeeded }
		// Apple's call can wait forever, for example on a phone without an Apple Account.
		guard let isRequired = await answer(within: .seconds(3), of: isRequired) else { return .noAnswer }
		guard isRequired else { return .notNeeded }
		let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
		guard let page = window?.rootViewController else { return .noAnswer }
		do {
			switch try await AgeRangeService.shared.requestAgeRange(ageGates: 13, 18, in: page) {
			case .sharing(let range): return .age(from: range.lowerBound)
			case .declinedSharing: return .notShared
			@unknown default: return .noAnswer
			}
		} catch {
			return .noAnswer
		}
	}

	/// Nil if `work` takes longer. It does not wait for work that ignores being cancelled.
	static func answer<Value: Sendable>(within limit: Duration, of work: @escaping @Sendable () async -> Value?) async -> Value? {
		let (answers, answer) = AsyncStream.makeStream(of: Value?.self)
		let working = Task { answer.yield(await work()) }
		let waiting = Task {
			try? await Task.sleep(for: limit)
			answer.yield(nil)
		}
		defer {
			working.cancel()
			waiting.cancel()
		}
		return await answers.first { _ in true } ?? nil
	}

	/// Nil if Apple gave no answer.
	@available(iOS 26.2, *) @Sendable private static func isRequired() async -> Bool? {
		// Xcode 26.2 brought this call. `docs/launch/check-app.sh` refuses a build from an older one.
		#if compiler(>=6.2.3)
		try? await AgeRangeService.shared.isEligibleForAgeFeatures
		#else
		false
		#endif
	}
}
