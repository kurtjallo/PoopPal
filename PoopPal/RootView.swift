import SwiftUI

struct RootView: View {
	@Binding var invite: OpenedInvite?
	@Environment(Friends.self) private var friends: Friends?
	@State private var selection = AppTab.today
	@State private var loggedEveryPoop = LoggedEveryPoopAnswer()
	@State private var timeZone = TimeZone.current

	init(invite: Binding<OpenedInvite?>) {
		_invite = invite
		// SwiftUI has no way to color a navigation title.
		UINavigationBar.appearance().largeTitleTextAttributes = [.foregroundColor: UIColor.cocoa]
		UINavigationBar.appearance().titleTextAttributes = [.foregroundColor: UIColor.cocoa]
	}

	var body: some View {
		TabView(selection: $selection) {
			ForEach(AppTab.allCases) { tab in
				Tab(tab.title, systemImage: tab.symbol, value: tab) {
					NavigationStack {
						screen(for: tab)
							.frame(maxWidth: .infinity, maxHeight: .infinity)
							.background(.screen)
							.navigationTitle(tab.title)
					}
				}
			}
		}
		.sheet(item: $invite) { AcceptInviteView(invite: $0, friends: friends) }
		.foregroundStyle(.cocoa)
		.fontDesign(.rounded)
		.environment(loggedEveryPoop)
		.environment(\.timeZone, timeZone)
		.onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange).receive(on: RunLoop.main)) { _ in
			timeZone = .current
		}
	}

	@ViewBuilder private func screen(for tab: AppTab) -> some View {
		switch tab {
		case .today: TodayView()
		case .patterns: PatternsView()
		case .settings: SettingsView()
		case .history:
			ContentUnavailableView(
				"Coming soon",
				systemImage: tab.symbol,
				description: Text("\(tab.title) is not built yet.")
			)
		}
	}
}
