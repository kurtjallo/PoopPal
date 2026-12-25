@preconcurrency import DeclaredAgeRange // its types do not say yet that they are safe to pass between threads
import UIKit

/// What Apple says about the person's age. The app asks only where a law tells apps to check it, such as in Texas.
/// The answer stays on this phone, and the app keeps only the age group.
nonisolated enum AgeCheck: Equatable {
	/// The lowest age in the range. Apple can use other ranges than the app asked for.
	case age(from: Int?)
	/// The person chose not to share their age range.
	case notShared
	/// Apple gave no answer, for example without a connection.
	case noAnswer
	/// No law asks for it here, so the person's own answer counts.
	case notNeeded

	enum Result: Equatable {
		/// If this is not final, the app asks again at the next start.
		case open(AgeGroup, isFinal: Bool)
		case tooYoung, notShared
	}

	/// If the two answers differ, the younger one counts.
	func result(for answer: AgeGroup) -> Result {
		switch self {
		case .age(let lowest):
			guard let lowest, lowest >= 13 else { return .tooYoung }
			return .open(lowest >= 18 ? answer : .teen, isFinal: true)
		case .notShared: return .notShared
		// Nobody must be locked out because Apple cannot be reached.
		case .noAnswer: return .open(answer, isFinal: false)
		case .notNeeded: return .open(answer, isFinal: true)
		}
	}

	@MainActor static func ask() async -> AgeCheck {
		guard #available(iOS 26.2, *), await isRequired() else { return .notNeeded }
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

	@available(iOS 26.2, *) private static func isRequired() async -> Bool {
		// Xcode 26.2 brought this call. `docs/launch/check-app.sh` refuses a build from an older one.
		#if compiler(>=6.2.3)
		(try? await AgeRangeService.shared.isEligibleForAgeFeatures) ?? false
		#else
		false
		#endif
	}
}
