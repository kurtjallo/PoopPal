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
					// At the largest size, "information" would break in the middle.
					.dynamicTypeSize(...DynamicTypeSize.accessibility4)
					.accessibilityAddTraits(.isHeader)
			}

			ForEach(advice.messages, id: \.self) { message in
				Text(message.logged)
					.fixedSize(horizontal: false, vertical: true)
				Text(message.says)
					.fixedSize(horizontal: false, vertical: true)

				Link(destination: message.source.url) {
					Text("Read more about \(message.source.topic) from \(message.source.name)")
						.fontWeight(.heavy)
						.foregroundStyle(.action)
						.multilineTextAlignment(.leading)
						.frame(minHeight: 44)
						.contentShape(.rect)
				}
			}
			.font(.reading)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
		.foregroundStyle(.cocoa)
		.padding(20)
		.chunky(advice.urgency == .information ? .sun : .advice)
	}
}

private extension Urgency {
	/// Only the emergency title gives an order, because its source says to get emergency help right away.
	var title: String {
		switch self {
		case .information, .soon: "Health information"
		case .rightAway: "Important health information"
		case .emergency: "Get emergency help now"
		}
	}

	var symbol: String {
		switch self {
		case .information: "info.circle.fill"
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
