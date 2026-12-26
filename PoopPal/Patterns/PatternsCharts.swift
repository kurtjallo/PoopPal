import Accessibility
import Charts
import SwiftUI

struct FrequencySection: View {
	enum Span: String, CaseIterable {
		case days = "14 days", weeks = "12 weeks"
	}

	let summary: PatternsSummary
	@State private var span = Span.days
	@Environment(\.dynamicTypeSize) private var textSize

	private var periods: [PatternsSummary.Period] {
		span == .days ? summary.days : summary.weeks
	}

	var body: some View {
		VStack(alignment: .leading, spacing: 16) {
			Text("How often you go")
				.font(.heading)
				.accessibilityAddTraits(.isHeader)
			if textSize.isAccessibilitySize {
				// The words in a segmented control stay small.
				VStack(alignment: .leading, spacing: 8) {
					ForEach(Span.allCases, id: \.self) { choice in
						Button { span = choice } label: {
							Label(choice.rawValue, systemImage: choice == span ? "checkmark.circle.fill" : "circle")
								.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
								.contentShape(.rect)
						}
						.buttonStyle(.plain)
						.foregroundStyle(choice == span ? .action : .cocoa)
						.accessibilityAddTraits(choice == span ? .isSelected : [])
					}
				}
			} else {
				Picker("Time shown", selection: $span) {
					ForEach(Span.allCases, id: \.self) { Text($0.rawValue) }
				}
				.pickerStyle(.segmented)
				.controlSize(.large)
			}
			FrequencyChart(periods: periods, title: span == .days ? "Poops per day" : "Poops per week", lastDay: summary.lastDayText)
		}
	}
}

struct FrequencyChart: View {
	let periods: [PatternsSummary.Period]
	let title: String
	let lastDay: String
	@Environment(\.dynamicTypeSize) private var textSize

	private var top: Int { max(2, periods.compactMap(\.poops).max() ?? 0) }
	private var emptyPeriods: Int { periods.prefix { $0.poops == nil }.count }

	var body: some View {
		VStack(alignment: .leading, spacing: 8) {
			Text(title).foregroundStyle(.mutedText)
			chart
				.frame(height: 180)
				// Half of the top number is above the chart.
				.padding(.top, textSize.isAccessibilitySize ? 24 : 0)
				.accessibilityElement(children: .ignore)
				.accessibilityLabel(title)
				.accessibilityValue(descriptor.spokenSummary)
				.accessibilityChartDescriptor(descriptor)
			// Text under the chart instead of axis labels, so it can wrap at large sizes.
			HStack(alignment: .top) {
				Text(periods[0].firstDay.shortText)
				Spacer()
				Text(lastDay)
			}
			.foregroundStyle(.mutedText)
			.accessibilityHidden(true)
			if emptyPeriods > 0 {
				Label("Before your first log", systemImage: "square.dashed")
					.foregroundStyle(.mutedText)
					.accessibilityHidden(true)
			}
		}
		.font(.supporting)
	}

	private var descriptor: FrequencyDescriptor {
		FrequencyDescriptor(periods: periods, title: title)
	}

	private func noDataBox(in chart: ChartProxy) -> some View {
		GeometryReader { space in
			if emptyPeriods > 0,
				let plot = chart.plotFrame.map({ space[$0] }),
				let left = chart.position(forX: -0.4),
				let right = chart.position(forX: Double(emptyPeriods) - 0.6) {
				Rectangle()
					.strokeBorder(.mutedText, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
					.frame(width: right - left, height: plot.height)
					.offset(x: plot.minX + left, y: plot.minY)
			}
		}
	}

	private func bar(at position: Double, poops: Int) -> some ChartContent {
		RectangleMark(
			xStart: .value("Start", position - 0.35),
			xEnd: .value("End", position + 0.35),
			yStart: .value("Bottom", 0),
			yEnd: .value("Poops", poops)
		)
		.foregroundStyle(.actionFill)
	}

	private var chart: some View {
		Chart {
			ForEach(Array(periods.enumerated()), id: \.offset) { index, period in
				bar(at: Double(index), poops: period.poops ?? 0)
			}
		}
		.chartBackground(content: noDataBox)
		.chartXScale(domain: -0.5...(Double(periods.count) - 0.5))
		.chartYScale(domain: 0...top)
		.chartXAxis(.hidden)
		.chartYAxis {
			AxisMarks(values: [0, top]) {
				AxisGridLine()
				AxisValueLabel().foregroundStyle(.mutedText)
			}
		}
	}
}

/// Lets VoiceOver read each bar and play the chart as sound.
struct FrequencyDescriptor: AXChartDescriptorRepresentable {
	let periods: [PatternsSummary.Period]
	let title: String

	var spokenSummary: String {
		let counts = periods.compactMap(\.poops)
		let start = periods[periods.count - counts.count].firstDay.shortText
		return "\(PatternsSummary.poopCount(counts.reduce(0, +))) since \(start). The highest bar is \(counts.max() ?? 0)."
	}

	func makeChartDescriptor() -> AXChartDescriptor {
		let names = periods.map(\.firstDay.shortText)
		let top = Double(max(1, periods.compactMap(\.poops).max() ?? 0))
		return AXChartDescriptor(
			title: title,
			summary: spokenSummary,
			xAxis: AXCategoricalDataAxisDescriptor(title: "Starting on", categoryOrder: names),
			yAxis: AXNumericDataAxisDescriptor(title: "Poops", range: 0...top, gridlinePositions: []) {
				PatternsSummary.poopCount(Int($0))
			},
			series: [AXDataSeriesDescriptor(
				name: title,
				isContinuous: false,
				dataPoints: zip(names, periods).map { name, period in
					AXDataPoint(x: name, y: period.poops.map(Double.init), label: period.poops == nil ? "Before your first log" : nil)
				}
			)]
		)
	}

	func updateChartDescriptor(_ descriptor: AXChartDescriptor) {
		let new = makeChartDescriptor()
		descriptor.title = new.title
		descriptor.summary = new.summary
		descriptor.xAxis = new.xAxis
		descriptor.yAxis = new.yAxis
		descriptor.series = new.series
	}
}
