import SwiftUI

struct RootView: View {
	@State private var selection = AppTab.today

	var body: some View {
		TabView(selection: $selection) {
			ForEach(AppTab.allCases) { tab in
				Tab(tab.title, systemImage: tab.symbol, value: tab) {
					NavigationStack {
						screen(for: tab).navigationTitle(tab.title)
					}
				}
			}
		}
	}

	@ViewBuilder private func screen(for tab: AppTab) -> some View {
		switch tab {
		case .patterns:
			PatternsView()
		case .settings:
			SettingsView()
		case .today, .history:
			ContentUnavailableView(
				"Coming soon",
				systemImage: tab.symbol,
				description: Text("\(tab.title) is not built yet.")
			)
		}
	}
}

#Preview {
	RootView()
}
