import SwiftUI

struct AdviceCard: View {
	let advice: Advice

	@Environment(\.dynamicTypeSize) private var textSize

	var body: some View {
		VStack(alignment: .leading, spacing: 12) {
			HStack(spacing: 12) {
				if !textSize.isAccessibilitySize { IconTile(symbol: advice.urgency.symbol, color: .adviceIcon) }
				Text(advice.urgency.title)
					.font(.heading)
					.accessibilityAddTraits(.isHeader)
			}

			Text(advice.message)
				.font(.reading)
				.fixedSize(horizontal: false, vertical: true)

			Link(destination: advice.source.url) {
				Text("Read more from \(advice.source.name)")
					.font(.reading.weight(.heavy))
					.foregroundStyle(.action)
					.multilineTextAlignment(.leading)
					.frame(minHeight: 44)
					.contentShape(.rect)
			}
		}
		.frame(maxWidth: .infinity, alignment: .leading)
		.foregroundStyle(.cocoa)
		.padding(20)
		.chunky(advice.urgency == .selfCare ? .sun : .advice)
	}
}

private extension Urgency {
	var title: String {
		switch self {
		case .selfCare: "Things you can try"
		case .soon: "Contact a doctor soon"
		case .rightAway: "Contact a doctor right away"
		case .emergency: "Get emergency help now"
		}
	}

	var symbol: String {
		switch self {
		case .selfCare: "leaf.fill"
		case .soon: "calendar"
		case .rightAway: "stethoscope"
		case .emergency: "phone.fill"
		}
	}
}

#Preview {
	ScrollView {
		ForEach(HealthRule.all.map(\.advice)) { AdviceCard(advice: $0) }
			.padding(.horizontal)
	}
}
