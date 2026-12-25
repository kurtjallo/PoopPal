import SwiftUI

struct RootView: View {
	@Binding var invite: OpenedInvite?
	@Environment(Friends.self) private var friends: Friends?
	@Environment(PushInbox.self) private var inbox: PushInbox?
	@Environment(\.ageGroup) private var ageGroup
	@State private var selection = AppTab.home
	/// The pages that are open on top of each tab.
	@State private var openPages: [AppTab: NavigationPath] = [:]
	@State private var isLogging = false
	@State private var loggedEveryPoop = LoggedEveryPoopAnswer()
	@State private var timeZone = TimeZone.current

	var body: some View {
		VStack(spacing: 0) {
			TabView(selection: $selection) {
				ForEach(AppTab.shown(for: ageGroup)) { tab in
					Tab(tab.title, systemImage: "circle", value: tab) {
						NavigationStack(path: pages(of: tab)) { screen(for: tab) }
							.toolbarVisibility(.hidden, for: .tabBar)
					}
				}
			}
			TabBar(tabs: AppTab.shown(for: ageGroup), selection: selection) { tab in
				if tab == selection { openPages[tab] = nil }
				selection = tab
			}
		}
		.ignoresSafeArea(.keyboard)
		// A sheet from here closes an open log, so the invite waits.
		.sheet(item: Binding { isLogging ? nil : invite } set: { invite = $0 }) {
			AcceptInviteView(invite: $0, friends: friends)
		}
		.onChange(of: inbox?.taps ?? 0, initial: true) { _, taps in
			guard taps > 0, ageGroup == .adult else { return }
			selection = .friends
			openPages[.friends] = nil
			Task { await friends?.refresh() }
		}
		.onChange(of: inbox?.arrivals) { Task { await friends?.refresh() } }
		.foregroundStyle(.cocoa)
		.font(.reading)
		.tint(.action)
		.environment(loggedEveryPoop)
		.environment(\.isLogging, $isLogging)
		.environment(\.timeZone, timeZone)
		.onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange).receive(on: RunLoop.main)) { _ in
			timeZone = .current
		}
	}

	private func pages(of tab: AppTab) -> Binding<NavigationPath> {
		Binding { openPages[tab] ?? NavigationPath() } set: { openPages[tab] = $0 }
	}

	@ViewBuilder private func screen(for tab: AppTab) -> some View {
		switch tab {
		case .home: HomeView()
		case .tracker: TrackerView()
		case .friends: FriendsView()
		case .settings: SettingsView()
		}
	}
}
