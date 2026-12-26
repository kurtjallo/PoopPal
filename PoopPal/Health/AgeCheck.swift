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

	enum Result: Equatable {
		case open(AgeGroup)
		case tooYoung, notShared
	}

	/// If the two answers differ, the younger one counts.
	/// - Parameter wasRefused: The last answer from Apple kept this person out.
	func result(for answer: AgeGroup, wasRefused: Bool) -> Result {
		switch self {
		case .age(let lowest):
			guard let lowest, lowest >= 13 else { return .tooYoung }
			return .open(lowest >= 18 ? answer : .teen)
		case .notShared: return .notShared
		case .notNeeded: return .open(answer)
		// Nobody must be locked out because Apple cannot be reached. But a lost connection must not undo a refusal.
		case .noAnswer: return wasRefused ? .notShared : .open(answer)
		}
	}

	@MainActor static func ask() async -> AgeCheck {
		guard #available(iOS 26.2, *) else { return .notNeeded }
		guard let isRequired = await isRequired() else { return .noAnswer }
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

	/// Nil if Apple gave no answer.
	@available(iOS 26.2, *) private static func isRequired() async -> Bool? {
		// Xcode 26.2 brought this call. `docs/launch/check-app.sh` refuses a build from an older one.
		#if compiler(>=6.2.3)
		try? await AgeRangeService.shared.isEligibleForAgeFeatures
		#else
		false
		#endif
	}
}
