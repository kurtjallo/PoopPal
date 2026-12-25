import SwiftUI

@main
struct PoopPalApp: App {
	@Environment(\.scenePhase) private var scenePhase
	@State private var storage: Result<EntryStore, any Error>?

	var body: some Scene {
		WindowGroup {
			Group {
				switch storage {
				case .success(let store):
					AdultGate { RootView().environment(store) }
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
		}
	}

	private func openStorage() {
		if case .success = storage { return }
		storage = Result { try EntryStore() }
	}
}
