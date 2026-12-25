import SwiftUI

@main
struct PoopPalApp: App {
	@UIApplicationDelegateAdaptor private var delegate: AppDelegate
	@Environment(\.scenePhase) private var scenePhase
	@State private var storage: Result<EntryStore, any Error>?
	/// Nil if this build has no server. The rest of the app works without it.
	@State private var account: Account?
	@State private var friends: Friends?
	@State private var notifications: Notifications?
	/// In memory only, because its code can add a friend.
	@State private var invite: OpenedInvite?
	@State private var cover = ScreenCover()
	private let links = InviteLinks(Bundle.main.infoDictionary ?? [:])

	var body: some Scene {
		WindowGroup {
			Group {
				switch storage {
				case .success(let store):
					AdultGate { RootView(invite: $invite) }
						.environment(store)
						.environment(account)
						.environment(friends)
						.environment(notifications)
						.environment(delegate.inbox)
						.onChange(of: store.changeCount) { account?.sync() }
						.task(id: friends?.owner) {
							await friends?.accountChanged()
							await notifications?.refresh()
						}
				case .failure:
					StorageErrorView(retry: openStorage)
				case nil:
					Color.clear
				}
			}
			.onChange(of: scenePhase, initial: true) {
				// iOS can start the app in the background while the phone is locked and the log is unreadable.
				if scenePhase != .background { openStorage() }
			}
			.task(id: scenePhase) {
				guard scenePhase == .active else { return }
				await account?.appOpened()
				await friends?.refresh()
				await notifications?.refresh()
			}
			.onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in cover.show() }
			.onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in cover.hide() }
			.onOpenURL { url in
				if let opened = links.open(url) { invite = opened }
			}
		}
	}

	private func openStorage() {
		if case .success = storage { return }
		storage = Result { try EntryStore() }
		if case .success(let store) = storage, let server = SupabaseServer(Bundle.main.infoDictionary ?? [:]) {
			let account = Account(store: store, server: server)
			self.account = account
			friends = Friends(account: account, server: server, links: links)
			let notifications = Notifications(
				account: account, server: server, phone: SystemNotifications(), isSandbox: PushService.isSandbox
			)
			delegate.inbox.onToken = { notifications.received(token: $0) }
			delegate.inbox.onFailure = { notifications.registrationDidFail() }
			self.notifications = notifications
		}
	}
}
