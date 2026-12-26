import SwiftUI

struct PatternsView: View {
	@Environment(EntryStore.self) private var store
	@Environment(\.timeZone) private var timeZone

	var body: some View {
		// Refreshes the days when midnight passes while the screen is open.
		TimelineView(.everyMinute) { _ in
			PatternsContent(summary: PatternsSummary(entries: store.entries, now: .now, timeZone: timeZone))
				.frame(maxWidth: .infinity, maxHeight: .infinity)
				.background(.screen)
		}
		.pageBar("Your patterns", color: .yellow)
	}
}

private struct PatternsContent: View {
	let summary: PatternsSummary

	private var hasPoops: Bool {
		summary.rhythm != .needsMorePoops(PatternsSummary.poopsForRhythm)
	}

	var body: some View {
		// A check-in can be on your period too, and the card then says what the comparison needs.
		if hasPoops || summary.period != nil {
			CardPage {
				FrequencySection(summary: summary).chartCard()
				if let period = summary.period { PeriodSection(comparison: period).chartCard() }
				// Every poop has a shape, a size, and a color, so all three lists are empty together.
				if !summary.shapes.isEmpty {
					VStack(alignment: .leading, spacing: 14) {
						Text("Most common in the last 30 days")
							.font(.heading)
							.accessibilityAddTraits(.isHeader)
							.padding(.horizontal, 4)
						CommonSection(title: "Shapes", tallies: summary.shapes, name: \.title) {
							StoolShapeArt(shape: $0, size: .large, color: .brown)
						}
						CommonSection(title: "Sizes", tallies: summary.sizes, name: \.title) {
							StoolShapeArt(shape: .smoothSnake, size: $0, color: .brown)
						}
						CommonSection(title: "Colors", tallies: summary.colors, name: \.title) {
							StoolShapeArt(shape: .smoothSnake, size: .large, color: $0)
						}
					}
				}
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

/// Compares days on your period with your other days. It describes the log and says nothing about health.
private struct PeriodSection: View {
	let comparison: PatternsSummary.PeriodComparison

	@Environment(\.dynamicTypeSize) private var textSize

	var body: some View {
		VStack(alignment: .leading, spacing: 16) {
			Text("On your period")
				.font(.heading)
				.accessibilityAddTraits(.isHeader)
			switch comparison {
			case .needsMoreDays(let onPeriod, let other):
				Text(PatternsSummary.periodHint(onPeriod: onPeriod, other: other))
			case .ready(let onPeriod, let other):
				let layout = textSize.isAccessibilitySize
					? AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
					: AnyLayout(HStackLayout(alignment: .top, spacing: 16))
				layout {
					column("Period days", onPeriod)
					column("Other days", other)
				}
				Text("The average and the most common shape, from days with a poop in the last 90 days.")
					.font(.supporting)
					.foregroundStyle(.mutedText)
			}
		}
	}

	private func column(_ title: String, _ group: PatternsSummary.DayGroup) -> some View {
		VStack(alignment: .leading, spacing: 6) {
			Text(title).font(.cardTitle)
			Text(group.average).font(.screenTitle).monospacedDigit()
			Text("poops a day").font(.supporting).foregroundStyle(.mutedText)
			StoolShapeArt(shape: group.commonShape, size: .large, color: .brown).frame(width: 64)
			Text(group.commonShape.title)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(title)
		.accessibilityValue("\(group.average) poops a day. Most common shape: \(group.commonShape.title)")
	}
}

private extension View {
	func chartCard() -> some View {
		padding(18).frame(maxWidth: .infinity, alignment: .leading).chunky(.card)
	}
}

/// The three most common choices, each with its count.
private struct CommonSection<Choice: Hashable & Sendable, Picture: View>: View {
	let title: String
	let tallies: [PatternsSummary.Tally<Choice>]
	let name: (Choice) -> String
	@ViewBuilder let picture: (Choice) -> Picture

	@Environment(\.dynamicTypeSize) private var textSize

	var body: some View {
		VStack(alignment: .leading, spacing: 16) {
			Text(title)
				.font(.cardTitle)
				.accessibilityAddTraits(.isHeader)
			ForEach(tallies.prefix(3), id: \.choice) { tally in
				let layout = textSize.isAccessibilitySize
					? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
					: AnyLayout(HStackLayout(spacing: 16))
				layout {
					picture(tally.choice).frame(width: 64)
					HStack(alignment: .firstTextBaseline) {
						Text(name(tally.choice))
						Spacer()
						Text(tally.poops, format: .number).monospacedDigit()
					}
				}
				.accessibilityElement(children: .ignore)
				.accessibilityLabel(name(tally.choice))
				.accessibilityValue(PatternsSummary.poopCount(tally.poops))
			}
		}
		.chartCard()
	}
}

private func sampleEntry(_ index: Int) -> LogEntry {
	let shapes: [StoolShape] = [.smoothSnake, .crackedLog, .smoothSnake, .softBlobs, .mushy]
	let sizes: [StoolSize] = [.medium, .large, .medium, .small]
	return LogEntry(
		kind: .poop(Poop(shape: shapes[index % 5], size: sizes[index % 4], color: index % 7 == 0 ? .green : .brown)),
		occurredAt: .now - Double(index) * 80_000,
		isOnPeriod: index % 28 < 5
	)
}

#Preview("About 200") {
	PatternsContent(summary: PatternsSummary(entries: (0..<200).map(sampleEntry), now: .now, timeZone: .current))
}

#Preview("Period check-in only") {
	PatternsContent(summary: PatternsSummary(
		entries: [LogEntry(kind: .checkIn, occurredAt: .now, isOnPeriod: true)], now: .now, timeZone: .current
	))
}

#Preview("Empty") {
	PatternsContent(summary: PatternsSummary(entries: [], now: .now, timeZone: .current))
}
