import SwiftUI

struct SettingsView: View {
	enum Page { case account, blocked, privacy }

	@Environment(EntryStore.self) private var store
	@Environment(Account.self) private var account: Account?
	@Environment(Friends.self) private var friends: Friends?
	@Environment(Notifications.self) private var notifications: Notifications?
	@Environment(\.ageGroup) private var ageGroup
	@Environment(\.askAgeAgain) private var askAgeAgain
	@State private var isDeleting = false

	var body: some View {
		HeaderPage(color: .blue) { _ in
			TabTitle(title: AppTab.settings.title)
		} content: {
			VStack(alignment: .leading, spacing: 22) {
				AccountCard(account: account)
				if let account, let friends, account.phase == .signedIn {
					SharingSection(account: account)
					if let notifications {
						NotificationSection(notifications: notifications, hasFriends: friends.list?.isEmpty == false)
					}
				}
				CardGroup(note: store.entries.isEmpty ? "There is nothing to export yet." : nil) {
					ExportLink(entries: store.entries)
				}
				CardGroup(note: HomeView.doctorReminder) {
					NavigationLink(value: Page.privacy) {
						TileLabel(title: "Privacy", symbol: "lock.fill", color: .headerPurple, opensPage: true)
					}
					.buttonStyle(.row)
					if let website = Website.ours {
						PrivacyPolicyLink(website: website)
						Link(destination: website.support) {
							TileLabel(title: "Support", symbol: "questionmark.bubble.fill", color: .tilePink, opensPage: true)
						}
						.buttonStyle(.row)
					}
				}
				if ageGroup == .teen {
					Button("I am 18 or over now", action: askAgeAgain).buttonStyle(.quiet(.action))
				}
				// The sheet stays open after the account is gone, because it asks about the log on this phone.
				if let account, account.phase == .signedIn || isDeleting {
					Button("Delete account", role: .destructive) { isDeleting = true }
						.buttonStyle(.quiet(.danger))
						.sheet(isPresented: $isDeleting) { DeleteAccountView(account: account) }
				}
			}
			.padding(.horizontal, 22)
			.padding(.vertical, 20)
		}
		.navigationDestination(for: Page.self, destination: page)
	}

	@ViewBuilder private func page(_ page: Page) -> some View {
		switch page {
		case .account: if let account { SignedInOnly(account: account) { AccountView(account: account) } }
		case .blocked: if let friends { BlockedPeopleView(friends: friends) }
		case .privacy: PrivacyView()
		}
	}
}

/// Goes back to Settings when the account signs out.
private struct SignedInOnly<Content: View>: View {
	let account: Account
	@ViewBuilder let content: Content
	@Environment(\.dismiss) private var dismiss

	var body: some View {
		content.onChange(of: account.phase) { _, phase in
			if phase == .signedOut { dismiss() }
		}
	}
}

/// A row of a `CardGroup`.
struct ExportLink: View {
	let entries: [LogEntry]

	var body: some View {
		ShareLink(item: LogExport(entries: entries), preview: SharePreview("PoopPal log")) {
			TileLabel(title: "Export your log", symbol: "square.and.arrow.up.fill", color: .actionFill, opensPage: true)
		}
		.buttonStyle(.row)
		.disabled(entries.isEmpty)
	}
}
