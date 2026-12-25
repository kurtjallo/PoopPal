import SwiftUI

struct RootView: View {
	@Binding var invite: OpenedInvite?
	@State private var selection = AppTab.today
	@Environment(Friends.self) private var friends: Friends?

	var body: some View {
		TabView(selection: $selection) {
			ForEach(AppTab.allCases) { tab in
				Tab(tab.title, systemImage: tab.symbol, value: tab) {
					NavigationStack {
						Group {
							if tab == .settings {
								SettingsView()
							} else if tab == .today {
								ScrollView { FriendsSection().padding(.horizontal, 22) }
									.refreshable { await friends?.refresh() }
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
		.sheet(item: $invite) { AcceptInviteView(invite: $0, friends: friends) }
	}
}

#Preview {
	RootView(invite: .constant(nil))
}
