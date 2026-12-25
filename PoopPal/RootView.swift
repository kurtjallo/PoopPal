import SwiftUI

struct RootView: View {
	@Binding var invite: OpenedInvite?
	@Environment(Friends.self) private var friends: Friends?
	@State private var selection = AppTab.today
	@State private var isLogging = false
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
		// A sheet from here closes an open log, so the invite waits.
		.sheet(item: Binding { isLogging ? nil : invite } set: { invite = $0 }) {
			AcceptInviteView(invite: $0, friends: friends)
		}
		.foregroundStyle(.cocoa)
		.fontDesign(.rounded)
		.environment(loggedEveryPoop)
		.environment(\.isLogging, $isLogging)
		.environment(\.timeZone, timeZone)
		.onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange).receive(on: RunLoop.main)) { _ in
			timeZone = .current
		}
	}

	@ViewBuilder private func screen(for tab: AppTab) -> some View {
		switch tab {
		case .today: TodayView()
		case .patterns: PatternsView()
		case .history: HistoryView()
		case .settings: SettingsView()
		}
	}
}
