import SwiftUI

struct SettingsView: View {
	@Environment(EntryStore.self) private var store
	@Environment(Account.self) private var account: Account?
	@Environment(Friends.self) private var friends: Friends?
	@Environment(Notifications.self) private var notifications: Notifications?

	var body: some View {
		List {
			if let account {
				AccountSection(account: account)
				if let friends, account.phase == .signedIn {
					SharingSection(account: account, friends: friends)
					if let notifications {
						NotificationSection(notifications: notifications, hasFriends: friends.list?.isEmpty == false)
					}
				}
			} else {
				Section {
					Label("Accounts are not available yet", systemImage: "person.crop.circle.badge.clock")
				} header: {
					Text("Account and backup")
				} footer: {
					Text(AccountSection.onlyOnThisPhone)
				}
			}
			DataSection(entries: store.entries, account: account)
			Section("About") {
				NavigationLink("Privacy") { PrivacyView() }
			}
		}
		.tint(.action)
	}
}

private struct DataSection: View {
	let entries: [LogEntry]
	let account: Account?
	@State private var isDeleting = false

	var body: some View {
		Section {
			ExportLink(entries: entries)
			// The sheet stays open after the account is gone, because it asks about the log on this phone.
			if let account, account.phase == .signedIn || isDeleting {
				Button("Delete account", systemImage: "trash", role: .destructive) { isDeleting = true }
					.foregroundStyle(.red)
					.sheet(isPresented: $isDeleting) { DeleteAccountView(account: account) }
			}
		} header: {
			Text("Your data")
		} footer: {
			Text(entries.isEmpty ? "There is nothing to export yet." : "The export is a spreadsheet file (CSV) with your whole log.")
		}
	}
}

struct ExportLink: View {
	let entries: [LogEntry]

	var body: some View {
		ShareLink(item: LogExport(entries: entries), preview: SharePreview("PoopPal log")) {
			Label("Export your log", systemImage: "square.and.arrow.up")
		}
		.disabled(entries.isEmpty)
	}
}
