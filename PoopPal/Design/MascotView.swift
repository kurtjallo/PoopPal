import SwiftUI

/// The app's character, as a rounded picture card. The drawings are in `Assets.xcassets/Mascot`.
/// The card keeps its colored background, because the white toilet disappears on a white screen.
/// VoiceOver skips it.
struct MascotView: View {
	enum Pose: CaseIterable {
		case waiting, celebrating, friends

		/// Smaller next to very large text, so the picture does not push the words off the screen.
		/// Smaller above the invite, so more of what a friend can see stays in view.
		func width(at textSize: DynamicTypeSize) -> CGFloat {
			if textSize.isAccessibilitySize { return 96 }
			return self == .friends ? 130 : 200
		}
	}

	let pose: Pose
	@Environment(\.dynamicTypeSize) private var textSize

	var body: some View {
		let width = pose.width(at: textSize)
		Image(picture)
			.resizable()
			.scaledToFit()
			.frame(width: width)
			.clipShape(.rect(cornerRadius: width * 0.2, style: .continuous))
			.accessibilityHidden(true)
	}

	private var picture: ImageResource {
		switch pose {
		case .waiting: .mascotWaiting
		case .celebrating: .mascotCelebrating
		case .friends: .mascotFriends
		}
	}
}

extension HealthCheck {
	/// The character never appears next to a health question or any advice, because it could look like a joke.
	var allowsMascot: Bool { questions.isEmpty && advice.isEmpty }
}

#Preview {
	ScrollView {
		ForEach(MascotView.Pose.allCases, id: \.self) { MascotView(pose: $0) }
	}
}
