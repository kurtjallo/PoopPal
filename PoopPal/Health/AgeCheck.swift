import DeclaredAgeRange
import UIKit

/// What Apple says about the person's age. The app asks only where a law tells apps to check it, such as in Texas.
/// The answer stays on this phone, and the app keeps only that the person may enter.
nonisolated enum AgeCheck: CaseIterable {
	case adult, under18
	/// The person chose not to share their age range.
	case notShared
	/// Apple gave no answer, for example without a connection.
	case noAnswer
	/// No law asks for it here, so the person's own answer counts.
	case notNeeded

	/// Without an answer from Apple, an adult must not be locked out. The app then asks again at the next start.
	var opensApp: Bool { self == .adult || self == .notNeeded || self == .noAnswer }
	var isFinal: Bool { self == .adult || self == .notNeeded }

	/// Apple can use other age groups than the app asked for, so only the lower end counts.
	init(lowestAge: Int?) {
		self = (lowestAge ?? 0) >= 18 ? .adult : .under18
	}

	@MainActor static func ask() async -> AgeCheck {
		guard #available(iOS 26.2, *), await isRequired() else { return .notNeeded }
		let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
		guard let page = window?.rootViewController else { return .noAnswer }
		do {
			switch try await AgeRangeService.shared.requestAgeRange(ageGates: 18, in: page) {
			case .sharing(let range): return AgeCheck(lowestAge: range.lowerBound)
			case .declinedSharing: return .notShared
			@unknown default: return .noAnswer
			}
		} catch {
			return .noAnswer
		}
	}

	@available(iOS 26.2, *) @MainActor private static func isRequired() async -> Bool {
		// Xcode 26.2 brought this call. `docs/launch/check-app.sh` refuses a build from an older one.
		#if compiler(>=6.2.3)
		(try? await AgeRangeService.shared.isEligibleForAgeFeatures) ?? false
		#else
		false
		#endif
	}
}
