import SwiftUI

/// The card at the top of Settings.
struct AccountCard: View {
	static let onlyOnThisPhone = "Your log is only on this phone. If you lose the phone or delete the app, you lose the log."

	/// Nil if this build has no server.
	let account: Account?
	@Environment(\.ageGroup) private var ageGroup
	@State private var isSigningIn = false

	var body: some View {
		if let account {
			switch account.phase {
			case .signedOut:
				Button { isSigningIn = true } label: {
					row(account.isBackupPaused ? "Sign in again" : "Back up your log", signedOutNote(account), opensPage: true)
				}
				.buttonStyle(.card())
				.sheet(isPresented: $isSigningIn) { SignInView(account: account) }
			case .signedIn:
				NavigationLink(value: SettingsView.Page.account) {
					row(account.profile?.name ?? "Your account", BackupWords(account: account).title, opensPage: true)
				}
				.buttonStyle(.card())
			}
		} else {
			row(ageGroup == .teen ? "Your log" : "Accounts are not available yet", Self.onlyOnThisPhone, opensPage: false)
				.chunky(.card)
				.accessibilityElement(children: .combine)
		}
	}

	private func signedOutNote(_ account: Account) -> String {
		if account.accountDisappeared { return "Your account was deleted. " + Self.onlyOnThisPhone }
		if account.isBackupPaused { return "You are signed out. New logs stay on this phone until you sign in again." }
		return Self.onlyOnThisPhone
	}

	private func row(_ title: String, _ detail: String, opensPage: Bool) -> some View {
		HStack(spacing: 14) {
			MascotFace()
			VStack(alignment: .leading, spacing: 2) {
				Text(title).font(.cardTitle)
				Text(detail).font(.supporting).foregroundStyle(.mutedText)
			}
			.multilineTextAlignment(.leading)
			.frame(maxWidth: .infinity, alignment: .leading)
			if opensPage { Chevron() }
		}
		.padding(.horizontal, 16)
		.padding(.vertical, 12)
	}
}

/// The capybara as a profile picture.
private struct MascotFace: View {
	@Environment(\.dynamicTypeSize) private var textSize

	var body: some View {
		if !textSize.isAccessibilitySize {
			Image(.mascotLaughing)
				.resizable()
				.scaledToFit()
				.frame(width: 130, height: 150)
				.offset(x: -3, y: 46)
				.frame(width: 62, height: 62)
				.background(.headerBlue)
				.clipShape(.circle)
				.accessibilityHidden(true)
		}
	}
}

/// Your name, how you are signed in, the backup, and sign out.
struct AccountView: View {
	let account: Account
	@State private var isChangingName = false
	@State private var isSigningOut = false
	@State private var signOutFailed = false

	var body: some View {
		let backup = BackupWords(account: account)
		CardPage {
			if let name = account.profile?.name {
				CardGroup(title: "Name", note: "Your friends see this name.") {
					detailRow(name, nil)
					Button { isChangingName = true } label: {
						TileLabel(title: "Change name", symbol: "pencil", color: .actionFill)
					}
					.buttonStyle(.row)
				}
				// The backup asks the server again, so a lost answer or an ended login shows here.
				.sheet(isPresented: $isChangingName) { account.sync() } content: { ChangeNameView(account: account, name: name) }
			}
			CardGroup {
				if let login = account.lastLogin { detailRow("Signed in with \(login.title)", nil) }
				detailRow(backup.title, backup.detail)
				if backup.canRetry {
					Button { account.sync(downloading: true) } label: {
						TileLabel(title: "Back up now", symbol: "arrow.clockwise", color: .actionFill)
					}
					.buttonStyle(.row)
				}
			}
			CardGroup {
				Button { isSigningOut = true } label: {
					TileLabel(title: "Sign out", symbol: "rectangle.portrait.and.arrow.right", color: .tileOrange)
				}
				.buttonStyle(.row)
				.confirmationDialog("Sign out?", isPresented: $isSigningOut, titleVisibility: .visible) {
					Button("Sign out and keep the log here") { signOut(erasingLog: false) }
					Button("Sign out and delete the log here", role: .destructive) { signOut(erasingLog: true) }
				} message: {
					Text(signOutMessage)
				}
			}
		}
		.pageBar("Your account", color: .blue)
		.alert("Your log could not be deleted", isPresented: $signOutFailed) {} message: {
			Text("You are still signed in. Try again.")
		}
	}

	private func detailRow(_ title: String, _ detail: String?) -> some View {
		VStack(alignment: .leading, spacing: 2) {
			Text(title).font(.cardTitle)
			if let detail { Text(detail).font(.supporting).foregroundStyle(.mutedText) }
		}
		.cardRow()
		.accessibilityElement(children: .combine)
	}

	private var signOutMessage: String {
		switch account.waitingCount {
		case 0: "Your backup stays on the server. Delete the log here if someone else will use this phone."
		case 1: "1 change is not backed up yet. If you delete the log here, you lose that change."
		case let count: "\(count) changes are not backed up yet. If you delete the log here, you lose those changes."
		}
	}

	private func signOut(erasingLog: Bool) {
		Task {
			do {
				try await account.signOut(erasingLog: erasingLog)
			} catch {
				signOutFailed = true
			}
		}
	}
}

private struct BackupWords {
	let account: Account

	var canRetry: Bool {
		switch account.backup {
		case .waitingForConnection, .failed: true
		case .running, .done: false
		}
	}

	var title: String {
		switch account.backup {
		case .running: "Backing up"
		case .done: "Backed up"
		case .waitingForConnection: "Waiting for a connection"
		case .failed: "The last backup did not finish"
		}
	}

	var detail: String? {
		switch account.backup {
		case .running: return nil
		case .done(let date): return date.formatted(date: .abbreviated, time: .shortened)
		case .waitingForConnection, .failed:
			let count = account.waitingCount
			if count == 0 { return "Everything you logged here is backed up." }
			return "\(count == 1 ? "1 change is" : "\(count) changes are") safe on this phone and will be sent later."
		}
	}
}
