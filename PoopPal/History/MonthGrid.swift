import SwiftUI

struct MonthGrid: View {
	let calendar: HistoryCalendar
	@Binding var month: HistoryMonth
	@Binding var selected: LocalDay

	@Environment(\.calendar) private var localCalendar

	var body: some View {
		VStack(spacing: 8) {
			HStack {
				arrow("Previous month", "chevron.left") { month = month.previous }
				Text(month.firstDay.monthText)
					.font(.cardTitle)
					.frame(maxWidth: .infinity)
					.accessibilityAddTraits(.isHeader)
				arrow("Next month", "chevron.right") { month = month.next }
					.disabled(month >= calendar.lastMonth)
					.opacity(month >= calendar.lastMonth ? 0.35 : 1)
			}
			Grid(horizontalSpacing: 0, verticalSpacing: 4) {
				GridRow {
					ForEach(0..<7, id: \.self) { column in
						Text(weekdayLetter(column))
							.font(.supporting)
							.foregroundStyle(.mutedText)
							.frame(maxWidth: .infinity)
					}
				}
				.accessibilityHidden(true)
				ForEach(month.weeks(firstWeekday: localCalendar.firstWeekday), id: \.self) { week in
					GridRow {
						ForEach(0..<7, id: \.self) { column in
							if let day = week[column] {
								cell(day)
							} else {
								Color.clear.frame(height: 1).accessibilityHidden(true)
							}
						}
					}
				}
			}
		}
		// Seven columns cannot hold larger numbers. Touch and hold shows the date in large text.
		.dynamicTypeSize(...DynamicTypeSize.accessibility1)
	}

	private func weekdayLetter(_ column: Int) -> String {
		localCalendar.veryShortStandaloneWeekdaySymbols[(localCalendar.firstWeekday - 1 + column) % 7]
	}

	private func arrow(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
		Button(title, systemImage: symbol, action: action)
			.labelStyle(.iconOnly)
			.font(.cardTitle)
			.foregroundStyle(.action)
			.frame(width: 44, height: 44)
			.contentShape(.rect)
	}

	private func cell(_ day: LocalDay) -> some View {
		let entries = calendar.entries(on: day)
		let poops = entries.count { $0.poop != nil }
		let checkIns = entries.count - poops
		return Button { selected = day } label: {
			DayCell(
				day: day,
				hasPoops: poops > 0,
				hasCheckIns: checkIns > 0,
				isSelected: day == selected,
				isToday: day == calendar.today
			)
		}
		.buttonStyle(.plain)
		.disabled(!calendar.canOpen(day))
		.opacity(calendar.canOpen(day) ? 1 : 0.35)
		.accessibilityLabel(day == calendar.today ? "Today, \(day.longText)" : day.longText)
		.accessibilityValue(spokenCounts(poops: poops, checkIns: checkIns))
		.accessibilityAddTraits(day == selected ? .isSelected : [])
		.accessibilityShowsLargeContentViewer { Text(day.longText) }
	}

	private func spokenCounts(poops: Int, checkIns: Int) -> String {
		var parts: [String] = []
		if poops > 0 { parts.append(PatternsSummary.poopCount(poops)) }
		if checkIns > 0 { parts.append(checkIns == 1 ? "1 check-in" : "\(checkIns) check-ins") }
		return parts.joined(separator: ", ")
	}
}

private struct DayCell: View {
	let day: LocalDay
	let hasPoops: Bool
	let hasCheckIns: Bool
	let isSelected: Bool
	let isToday: Bool

	var body: some View {
		VStack(spacing: 3) {
			Text(day.day, format: .number)
				.font(.system(.body, design: .rounded, weight: isToday || isSelected ? .heavy : .medium))
				.foregroundStyle(isSelected ? .onAction : isToday ? .action : .cocoa)
				.minimumScaleFactor(0.6)
				.lineLimit(1)
			HStack(spacing: 4) {
				if hasPoops {
					Circle().fill(isSelected ? .onAction : .stoolBrown).frame(width: 8)
				}
				if hasCheckIns {
					Circle().strokeBorder(isSelected ? .onAction : .action, lineWidth: 2).frame(width: 8)
				}
			}
			.frame(height: 8)
		}
		.frame(maxWidth: .infinity, minHeight: 48)
		.background(isSelected ? .action : .clear, in: .rect(cornerRadius: 16))
		.contentShape(.rect)
	}
}

/// Says what the marks in the grid mean.
struct MonthLegend: View {
	var body: some View {
		ViewThatFits(in: .horizontal) {
			HStack(spacing: 20) { items }
			VStack(alignment: .leading) { items }
		}
		.font(.supporting)
		.foregroundStyle(.mutedText)
		.accessibilityHidden(true)
	}

	@ViewBuilder private var items: some View {
		HStack(spacing: 6) {
			Circle().fill(.stoolBrown).frame(width: 8, height: 8)
			Text("Poop")
		}
		HStack(spacing: 6) {
			Circle().strokeBorder(.action, lineWidth: 2).frame(width: 8, height: 8)
			Text("Check-in")
		}
	}
}
