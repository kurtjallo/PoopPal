import SwiftUI

struct PatternsView: View {
	@Environment(EntryStore.self) private var store
	@Environment(\.timeZone) private var timeZone

	var body: some View {
		// Refreshes the days when midnight passes while the screen is open.
		TimelineView(.everyMinute) { _ in
			PatternsContent(summary: PatternsSummary(entries: store.entries, now: .now, timeZone: timeZone))
		}
	}
}

private struct PatternsContent: View {
	let summary: PatternsSummary

	private var hasPoops: Bool {
		summary.rhythm != .needsMorePoops(PatternsSummary.poopsForRhythm)
	}

	var body: some View {
		if hasPoops {
			ScrollView {
				VStack(alignment: .leading, spacing: 32) {
					Text(summary.headline)
						.font(.system(.largeTitle, design: .rounded, weight: .heavy))
						.accessibilityAddTraits(.isHeader)
					FrequencySection(summary: summary)
					CommonSection(title: "Common shapes", tallies: summary.shapes, name: \.patternsName) { _ in EmptyView() }
					CommonSection(title: "Common sizes", tallies: summary.sizes, name: \.patternsName) { SizeDot(size: $0) }
					CommonSection(title: "Common colors", tallies: summary.colors, name: \.patternsName) { ColorDot(color: $0) }
				}
				.frame(maxWidth: .infinity, alignment: .leading)
				.padding()
			}
		} else {
			ContentUnavailableView(
				"No poops logged yet",
				systemImage: "chart.bar",
				description: Text("\(summary.headline).")
			)
		}
	}
}

/// The three most common choices, each with a bar.
private struct CommonSection<Choice: Hashable & Sendable, Picture: View>: View {
	let title: String
	let tallies: [PatternsSummary.Tally<Choice>]
	let name: (Choice) -> String
	@ViewBuilder let picture: (Choice) -> Picture

	var body: some View {
		if let most = tallies.first?.poops {
			VStack(alignment: .leading, spacing: 16) {
				VStack(alignment: .leading) {
					Text(title)
						.font(.system(.title2, design: .rounded, weight: .bold))
						.accessibilityAddTraits(.isHeader)
					Text("Last 30 days")
						.foregroundStyle(.secondary)
				}
				ForEach(tallies.prefix(3), id: \.choice) { tally in
					HStack(spacing: 16) {
						picture(tally.choice)
						VStack(alignment: .leading, spacing: 6) {
							HStack(alignment: .firstTextBaseline) {
								Text(name(tally.choice))
								Spacer()
								Text(tally.poops, format: .number).monospacedDigit()
							}
							.font(.system(.title3, design: .rounded, weight: .semibold))
							CountBar(poops: tally.poops, most: most)
						}
					}
					.accessibilityElement(children: .ignore)
					.accessibilityLabel(name(tally.choice))
					.accessibilityValue(PatternsSummary.poopCount(tally.poops))
				}
			}
		}
	}
}

#Preview("About 200") {
	PatternsContent(summary: PatternsSummary(
		entries: (0..<200).map { index in
			LogEntry(
				kind: .poop(Poop(
					shape: [.smoothSnake, .crackedLog, .smoothSnake, .softBlobs, .mushy][index % 5],
					size: [.medium, .large, .medium, .small][index % 4],
					color: index % 7 == 0 ? .green : .brown
				)),
				occurredAt: .now - Double(index) * 80_000
			)
		},
		now: .now,
		timeZone: .current
	))
}

#Preview("Empty") {
	PatternsContent(summary: PatternsSummary(entries: [], now: .now, timeZone: .current))
}
