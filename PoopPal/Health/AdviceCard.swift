import SwiftUI

struct AdviceCard: View {
	let advice: Advice

	var body: some View {
		VStack(alignment: .leading, spacing: 12) {
			Label {
				Text(advice.urgency.title)
			} icon: {
				Image(systemName: advice.urgency.symbol)
					.foregroundStyle(advice.urgency.color)
			}
			.font(.cardTitle)
			.accessibilityAddTraits(.isHeader)

			Text(advice.message)
				.font(.supporting)
				.fixedSize(horizontal: false, vertical: true)

			Link(destination: advice.source.url) {
				Text("Read more from \(advice.source.name)")
					.font(.supporting.bold())
					.foregroundStyle(.action)
					.multilineTextAlignment(.leading)
					.frame(minHeight: 44)
					.contentShape(.rect)
			}
		}
		.frame(maxWidth: .infinity, alignment: .leading)
		.foregroundStyle(.cocoa)
		.padding(20)
		.background(.softCard, in: .rect(cornerRadius: 26))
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

	var color: Color {
		switch self {
		case .selfCare, .soon: .action
		case .rightAway: .orange
		case .emergency: .red
		}
	}
}

#Preview {
	ScrollView {
		ForEach(HealthRule.all.map(\.advice)) { AdviceCard(advice: $0) }
			.padding(.horizontal)
	}
}
