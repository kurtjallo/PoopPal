import SwiftUI

@main
struct PoopPalApp: App {
	@Environment(\.scenePhase) private var scenePhase
	@State private var storage: Result<EntryStore, any Error>?
	/// Nil if this build has no server. The rest of the app works without it.
	@State private var account: Account?

	var body: some Scene {
		WindowGroup {
			Group {
				switch storage {
				case .success(let store):
					AdultGate { RootView() }
						.environment(store)
						.environment(account)
						.onChange(of: store.changeCount) { account?.sync() }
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
				if scenePhase == .active { await account?.appOpened() }
			}
		}
	}

	private func openStorage() {
		if case .success = storage { return }
		storage = Result { try EntryStore() }
		if case .success(let store) = storage, let server = SupabaseServer(Bundle.main.infoDictionary ?? [:]) {
			account = Account(store: store, server: server)
		}
	}
}
