import SwiftUI

struct MonthGrid: View {
	let calendar: HistoryCalendar
	@Binding var month: HistoryMonth
	@Binding var selected: LocalDay

	@Environment(\.calendar) private var localCalendar

	private var hasCheckIns: Bool {
		month.weeks(firstWeekday: 1).joined().contains { day in
			day.map { calendar.entries(on: $0).contains { $0.poop == nil } } ?? false
		}
	}

	var body: some View {
		VStack(spacing: 6) {
			HStack {
				arrow("Previous month", "chevron.left") { month = month.previous }
				Text(month.firstDay.year == calendar.today.year ? month.firstDay.monthName : month.firstDay.monthText)
					.font(.heading)
					.frame(maxWidth: .infinity)
					.accessibilityLabel(month.firstDay.monthText)
					.accessibilityAddTraits(.isHeader)
				arrow("Next month", "chevron.right") { month = month.next }
					.disabled(month >= calendar.lastMonth)
					.opacity(month >= calendar.lastMonth ? 0.35 : 1)
			}
			Grid(horizontalSpacing: 3, verticalSpacing: 5) {
				GridRow {
					ForEach(0..<7, id: \.self) { column in
						Text(weekdayLetter(column))
							.font(.supporting.weight(.heavy))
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
			if hasCheckIns {
				HStack(spacing: 6) {
					CheckInMark()
					Text("Check-in")
				}
				.font(.supporting)
				.foregroundStyle(.mutedText)
				.accessibilityHidden(true)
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
			.labelStyle(.tapTargetIcon)
			.accessibilityLabel(title)
			.font(.system(size: 20, weight: .black))
			.foregroundStyle(.mutedText)
	}

	private func cell(_ day: LocalDay) -> some View {
		let entries = calendar.entries(on: day)
		let poops = entries.count { $0.poop != nil }
		let checkIns = entries.count - poops
		return Button { selected = day } label: {
			DayCell(
				day: day,
				poops: poops,
				hasCheckIns: checkIns > 0,
				isSelected: day == selected,
				isToday: day == calendar.today
			)
		}
		.buttonStyle(.plain)
		.disabled(!calendar.canOpen(day))
		.opacity(calendar.canOpen(day) ? 1 : 0.45)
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

/// A day with a poop shows the poop instead of the date. If there are more, their count is on it.
private struct DayCell: View {
	let day: LocalDay
	let poops: Int
	let hasCheckIns: Bool
	let isSelected: Bool
	let isToday: Bool

	private let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

	var body: some View {
		Group {
			if poops > 0 {
				PoopSwirl()
			} else {
				Text(day.day, format: .number)
					.font(.system(.callout, design: .rounded, weight: .heavy))
					.foregroundStyle(isSelected ? .onHeader : .mutedText)
					.minimumScaleFactor(0.6)
					.lineLimit(1)
			}
		}
		.overlay(alignment: .topTrailing) {
			if poops > 1 { CountMark(count: poops).offset(x: 10, y: -7) }
		}
		.overlay(alignment: .topLeading) {
			if hasCheckIns { CheckInMark().offset(x: -9, y: -5) }
		}
		.frame(maxWidth: .infinity, minHeight: 44)
		.background {
			if isSelected {
				shape.fill(.headerYellowEdge).offset(y: 4)
				shape.fill(.headerYellow)
			} else if isToday {
				shape.strokeBorder(.line, lineWidth: 2.5)
			}
		}
		// The yellow is the same in both modes, so the poop on it is too.
		.environment(\.colorScheme, isSelected ? .light : colorScheme)
		.contentShape(.rect)
	}

	@Environment(\.colorScheme) private var colorScheme
}

/// How many poops a day has.
private struct CountMark: View {
	let count: Int

	var body: some View {
		Text(count, format: .number)
			.font(.system(.caption2, design: .rounded, weight: .black))
			.foregroundStyle(.screen)
			.lineLimit(1)
			.fixedSize()
			.padding(.horizontal, 4)
			.frame(minWidth: 18, minHeight: 18)
			.background(.action, in: .capsule)
			.background { Capsule().fill(.screen).padding(-1.5) }
	}
}

private struct CheckInMark: View {
	var body: some View {
		Circle().fill(.actionFill).strokeBorder(.screen, lineWidth: 1.5).frame(width: 12, height: 12)
	}
}
