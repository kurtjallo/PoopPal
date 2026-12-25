import SwiftUI

struct RootView: View {
	@State private var selection = AppTab.today

	var body: some View {
		TabView(selection: $selection) {
			ForEach(AppTab.allCases) { tab in
				Tab(tab.title, systemImage: tab.symbol, value: tab) {
					NavigationStack {
						Group {
							if tab == .settings {
								SettingsView()
							} else {
								ContentUnavailableView(
									"Coming soon",
									systemImage: tab.symbol,
									description: Text("\(tab.title) is not built yet.")
								)
							}
						}
						.navigationTitle(tab.title)
					}
				}
			}
		}
	}
}

#Preview {
	RootView()
}
