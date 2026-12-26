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
					AgeGate { RootView(invite: $invite).modifier(ServerWork()) }
						.environment(store)
						.environment(account)
						.environment(friends)
						.environment(notifications)
						.environment(delegate.inbox)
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

/// Keeps the backup, the friends, and the notifications up to date. It is inside the age check,
/// so it does nothing before that check, and nothing at all for someone from 13 to 17.
private struct ServerWork: ViewModifier {
	@Environment(EntryStore.self) private var store
	@Environment(Account.self) private var account: Account?
	@Environment(Friends.self) private var friends: Friends?
	@Environment(Notifications.self) private var notifications: Notifications?
	@Environment(\.mayUseServer) private var mayUseServer
	@Environment(\.scenePhase) private var scenePhase

	func body(content: Content) -> some View {
		content
			.onChange(of: store.changeCount) { if mayUseServer { account?.sync() } }
			.task(id: mayUseServer ? friends?.owner : nil) {
				guard mayUseServer else { return }
				await friends?.accountChanged()
				await notifications?.refresh()
			}
			.task(id: mayUseServer && scenePhase == .active) {
				guard mayUseServer, scenePhase == .active else { return }
				await account?.appOpened()
				await friends?.refresh()
				await notifications?.refresh()
			}
	}
}
