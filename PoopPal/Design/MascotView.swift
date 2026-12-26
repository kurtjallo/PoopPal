import SwiftUI

/// The app's character, without a background. VoiceOver skips it.
///
/// It fills the space it gets. Next to very large text it shrinks and then goes away, so it never pushes words off the screen.
struct MascotView: View {
	enum Mood: CaseIterable {
		case hello, waiting, laughing, celebrating, friends, privacy, oops
		/// With a blanket and a hot water bottle, for a log on your period.
		case cozy
	}

	let mood: Mood
	@Environment(\.dynamicTypeSize) private var textSize

	static func isShown(at textSize: DynamicTypeSize) -> Bool { textSize <= .accessibility2 }

	static func maxHeight(at textSize: DynamicTypeSize) -> CGFloat {
		textSize.isAccessibilitySize ? 110 : .infinity
	}

	var body: some View {
		if Self.isShown(at: textSize) {
			Image(picture)
				.resizable()
				.scaledToFit()
				.frame(maxHeight: Self.maxHeight(at: textSize))
				.accessibilityHidden(true)
		}
	}

	private var picture: ImageResource {
		switch mood {
		case .hello: .mascotHello
		case .waiting: .mascotWaiting
		case .laughing: .mascotLaughing
		case .celebrating: .mascotCelebrating
		case .friends: .mascotFriends
		case .privacy: .mascotPrivacy
		case .oops: .mascotOops
		case .cozy: .mascotCozy
		}
	}
}

extension HealthCheck {
	/// The character never appears next to a health question or any advice, because it could look like a joke.
	var allowsMascot: Bool { questions.isEmpty && advice.isEmpty }
}

extension LogEntry {
	/// False if the log holds a health answer or leads to a health question.
	/// The character then stays away, also when the log does not save.
	var allowsMascot: Bool {
		guard let poop else { return false }
		return symptoms.isEmpty && poop.colorCause == nil && poop.color != .red && poop.color != .black
	}
}

#Preview {
	ScrollView {
		ForEach(MascotView.Mood.allCases, id: \.self) { MascotView(mood: $0).frame(height: 200) }
	}
	.background(.headerBlue)
}
