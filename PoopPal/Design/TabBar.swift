import SwiftUI

/// The tabs. The system tab bar cannot show icons in several colors.
struct TabBar: View {
	let tabs: [AppTab]
	let selection: AppTab
	/// Also called for the open tab, which then goes back to its first page.
	let select: (AppTab) -> Void

	var body: some View {
		HStack(spacing: 0) {
			ForEach(tabs) { tab in
				Button { select(tab) } label: { label(tab).accessibilityHidden(true) }
					.buttonStyle(.plain)
					.accessibilityLabel(tab.title)
					.accessibilityAddTraits(tab == selection ? .isSelected : [])
					.accessibilityShowsLargeContentViewer {
						TabIcon(tab: tab)
						Text(tab.title)
					}
			}
		}
		.padding(.horizontal, 14)
		.padding(.top, 8)
		.padding(.bottom, 4)
		.background(.screen, ignoresSafeAreaEdges: .bottom)
		.overlay(alignment: .top) { Rectangle().fill(.line).frame(height: 2.5) }
		.accessibilityElement(children: .contain)
		.accessibilityAddTraits(.isTabBar)
		.sensoryFeedback(.selection, trigger: selection)
	}

	private func label(_ tab: AppTab) -> some View {
		let isSelected = tab == selection
		let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
		return VStack(spacing: 2) {
			TabIcon(tab: tab).frame(width: 29, height: 29)
			// The large content viewer replaces larger text, as in the system tab bar.
			Text(tab.title)
				.font(.system(size: 12, weight: .heavy, design: .rounded))
				.foregroundStyle(isSelected ? .action : .mutedText)
		}
		.frame(width: 78, height: 58)
		.background { if isSelected { shape.fill(.actionSoft).strokeBorder(.actionSoftEdge, lineWidth: 2.5) } }
		.frame(maxWidth: .infinity)
		.contentShape(.rect)
	}
}

/// Drawn in a space of 32 by 32. The colors stay the same in dark mode.
private struct TabIcon: View {
	let tab: AppTab

	var body: some View {
		Canvas { context, size in
			context.scaleBy(x: size.width / 32, y: size.height / 32)
			switch tab {
			case .home: home(context)
			case .tracker: tracker(context)
			case .friends: friends(context)
			case .settings: settings(context)
			}
		}
		.accessibilityHidden(true)
	}

	private static let red = Color(red: 0.94, green: 0.28, blue: 0.24)
	private static let brown = Color(red: 0.54, green: 0.29, blue: 0.16)
	private static let fur = Color(red: 0.85, green: 0.48, blue: 0.18)
	private static let lightFur = Color(red: 0.94, green: 0.68, blue: 0.35)

	private func home(_ context: GraphicsContext) {
		let wall = Path { path in
			path.addLines([CGPoint(x: 4, y: 15), CGPoint(x: 16, y: 4), CGPoint(x: 28, y: 15), CGPoint(x: 28, y: 29), CGPoint(x: 4, y: 29)])
			path.closeSubpath()
		}
		context.fill(wall.intersection(Path(roundedRect: CGRect(x: 4, y: 0, width: 24, height: 29), cornerRadius: 3)), with: .color(.headerYellow))
		let roof = Path { $0.addLines([CGPoint(x: 2.5, y: 16), CGPoint(x: 16, y: 3.5), CGPoint(x: 29.5, y: 16)]) }
		context.stroke(roof, with: .color(Self.red), style: StrokeStyle(lineWidth: 4.4, lineCap: .round, lineJoin: .round))
		context.fill(Path(roundedRect: CGRect(x: 12, y: 18, width: 8, height: 11), cornerRadius: 2), with: .color(Self.brown))
	}

	private func tracker(_ context: GraphicsContext) {
		let page = Path(roundedRect: CGRect(x: 3, y: 5, width: 26, height: 24), cornerRadius: 6, style: .continuous)
		context.fill(page, with: .color(.white))
		context.stroke(page, with: .color(Color(red: 0.85, green: 0.81, blue: 0.78)), lineWidth: 2)
		context.fill(page.intersection(Path(CGRect(x: 0, y: 0, width: 32, height: 13))), with: .color(Self.red))
		var poop = context
		poop.translateBy(x: 9, y: 14.5)
		poop.scaleBy(x: 0.6, y: 0.53)
		poop.fill(PoopSwirl.outline, with: .color(Self.brown))
	}

	private func friends(_ context: GraphicsContext) {
		person(context, head: CGRect(x: 15, y: 5, width: 12, height: 12), body: CGRect(x: 11, y: 18, width: 20, height: 10), color: Self.lightFur)
		person(context, head: CGRect(x: 5, y: 5, width: 14, height: 14), body: CGRect(x: 1, y: 19, width: 22, height: 10), color: Self.fur)
	}

	private func person(_ context: GraphicsContext, head: CGRect, body: CGRect, color: Color) {
		context.fill(Path(ellipseIn: head), with: .color(color))
		let radii = RectangleCornerRadii(topLeading: 9, bottomLeading: 2, bottomTrailing: 2, topTrailing: 9)
		context.fill(Path(roundedRect: body, cornerRadii: radii), with: .color(color))
	}

	private func settings(_ context: GraphicsContext) {
		for step in 0..<4 {
			var tooth = context
			tooth.translateBy(x: 16, y: 16)
			tooth.rotate(by: .degrees(Double(step) * 45))
			tooth.fill(Path(roundedRect: CGRect(x: -3.5, y: -14, width: 7, height: 28), cornerRadius: 3), with: .color(.headerPurple))
		}
		context.fill(Path(ellipseIn: CGRect(x: 6, y: 6, width: 20, height: 20)), with: .color(.headerPurple))
		context.fill(Path(ellipseIn: CGRect(x: 11.5, y: 11.5, width: 9, height: 9)), with: .color(.white))
	}
}

#Preview {
	TabBar(tabs: AppTab.allCases, selection: .home) { _ in }
}
