import SwiftUI

/// A page of cards that scrolls, under a system navigation bar.
struct CardPage<Content: View>: View {
	@ViewBuilder let content: Content

	var body: some View {
		ScrollView {
			VStack(alignment: .leading, spacing: 24) { content }
				.frame(maxWidth: .infinity, alignment: .leading)
				.padding(.horizontal, 22)
				.padding(.vertical, 20)
		}
		.background(.screen)
		.foregroundStyle(.cocoa)
		.font(.reading)
	}
}

/// Rows in one card, with lines between them. The words above and below explain the group.
struct CardGroup<Rows: View>: View {
	var title: String?
	var note: String?
	@ViewBuilder let rows: Rows

	var body: some View {
		VStack(alignment: .leading, spacing: 10) {
			if let title {
				Text(title)
					.font(.heading)
					.accessibilityAddTraits(.isHeader)
					.padding(.horizontal, 4)
			}
			Group(subviews: rows) { rows in
				if !rows.isEmpty {
					VStack(spacing: 0) {
						ForEach(rows) { row in
							if row.id != rows.first?.id { Rectangle().fill(.line).frame(height: 2.5) }
							row
						}
					}
					.clipShape(.rect(cornerRadius: 22, style: .continuous))
					.chunky(.card)
				}
			}
			if let note {
				Text(note)
					.font(.supporting)
					.foregroundStyle(.mutedText)
					.padding(.horizontal, 4)
			}
		}
	}
}

extension View {
	/// The size and margins of one row in a `CardGroup`.
	func cardRow() -> some View {
		frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
			.padding(.horizontal, 16)
			.padding(.vertical, 12)
			.contentShape(.rect)
	}
}

/// A whole row of a `CardGroup` as a button.
struct RowButtonStyle: ButtonStyle {
	var color = Color.cocoa
	@Environment(\.isEnabled) private var isEnabled

	func makeBody(configuration: Configuration) -> some View {
		configuration.label
			.font(.cardTitle)
			.foregroundStyle(color)
			.multilineTextAlignment(.leading)
			.opacity(isEnabled ? 1 : 0.45)
			.cardRow()
			.background(configuration.isPressed ? .actionSoft : .clear)
	}
}

extension ButtonStyle where Self == RowButtonStyle {
	static var row: Self { Self() }
	static func row(_ color: Color) -> Self { Self(color: color) }
}

/// An icon on a colored tile, and a title.
struct TileLabel: View {
	let title: String
	let symbol: String
	let color: Color
	var opensPage = false

	@Environment(\.dynamicTypeSize) private var textSize

	var body: some View {
		HStack(spacing: 14) {
			if !textSize.isAccessibilitySize { IconTile(symbol: symbol, color: color) }
			Text(title).font(.cardTitle).frame(maxWidth: .infinity, alignment: .leading)
			if opensPage { Chevron() }
		}
	}
}

struct IconTile: View {
	let symbol: String
	let color: Color

	var body: some View {
		Image(systemName: symbol)
			.font(.system(size: 20, weight: .black))
			.foregroundStyle(.white)
			.frame(width: 42, height: 42)
			.background(color, in: .rect(cornerRadius: 13, style: .continuous))
			.accessibilityHidden(true)
	}
}

struct Chevron: View {
	var body: some View {
		Image(systemName: "chevron.forward")
			.font(.system(size: 16, weight: .black))
			.foregroundStyle(.mutedText.opacity(0.6))
			.accessibilityHidden(true)
	}
}

/// One idea with an icon, a title, and a sentence or two.
struct PointRow: View {
	let title: String
	let symbol: String
	let text: String

	@Environment(\.dynamicTypeSize) private var textSize

	var body: some View {
		HStack(alignment: .top, spacing: 14) {
			if !textSize.isAccessibilitySize { IconTile(symbol: symbol, color: .actionFill) }
			VStack(alignment: .leading, spacing: 4) {
				Text(title).font(.cardTitle)
				Text(text).font(.supporting).foregroundStyle(.mutedText)
			}
		}
		.padding(.vertical, 4)
		.cardRow()
		.accessibilityElement(children: .combine)
	}
}

extension View {
	/// A page that opens from a tab keeps the color of that tab.
	func pageBar(_ title: String, color: HeaderColor? = nil) -> some View {
		navigationTitle(title)
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .principal) {
					Text(title)
						.font(.heading)
						.foregroundStyle(color == nil ? .cocoa : .onHeader)
						.lineLimit(1)
						.minimumScaleFactor(0.6)
						.accessibilityAddTraits(.isHeader)
				}
			}
			.toolbarBackground(color?.color ?? .screen, for: .navigationBar)
			.toolbarBackground(.visible, for: .navigationBar)
			.toolbarColorScheme(color == nil ? nil : .light, for: .navigationBar)
	}

	/// Buttons that stay at the bottom while the page scrolls.
	func bottomBar(@ViewBuilder _ content: () -> some View) -> some View {
		safeAreaInset(edge: .bottom, spacing: 0) {
			VStack(spacing: 10) { content() }
				.padding(.horizontal, 22)
				.padding(.vertical, 12)
				.frame(maxWidth: .infinity)
				.background(.screen)
				.foregroundStyle(.cocoa)
				// A taller bar would leave no room to read the page.
				.dynamicTypeSize(...DynamicTypeSize.accessibility2)
		}
	}
}
