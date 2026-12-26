import SwiftUI

/// Replaces every health message and question for someone under 18.
struct TellAnAdultCard: View {
	var body: some View {
		VStack(alignment: .leading, spacing: 12) {
			Text("Tell an adult you trust")
				.font(.heading)
				.accessibilityAddTraits(.isHeader)
			Text("You logged something that can need a doctor. Show it to a parent or another adult you trust today. If you feel very ill, tell them now, or call your local emergency number.")
				.font(.reading)
				.fixedSize(horizontal: false, vertical: true)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
		.foregroundStyle(.cocoa)
		.padding(20)
		.chunky(.advice)
	}
}

nonisolated extension HealthCheck {
	/// True if an adult would see a serious message, or the question that leads to one.
	var needsAnAdult: Bool {
		advice.contains { $0.urgency >= .soon } || questions.contains { if case .color = $0 { true } else { false } }
	}
}

nonisolated extension LogResult {
	var needsAnAdult: Bool {
		guard case .calm(let advice, let question) = self else { return false }
		return HealthCheck(advice: advice, questions: []).needsAnAdult || question != nil
	}
}
