import SwiftUI

struct AccountSection: View {
	static let onlyOnThisPhone = "Your log is only on this phone. If you lose the phone or delete the app, you lose the log."

	let account: Account
	@State private var isSigningIn = false
	@State private var isSigningOut = false
	@State private var signOutFailed = false

	var body: some View {
		Section {
			switch account.phase {
			case .signedOut: signedOut
			case .signedIn: signedIn
			}
		} header: {
			Text("Account and backup")
		} footer: {
			if account.phase == .signedOut {
				Text(signedOutNote)
			}
		}
		.sheet(isPresented: $isSigningIn) { SignInView(account: account) }
		.alert("Your log could not be deleted", isPresented: $signOutFailed) {} message: {
			Text("You are still signed in. Try again.")
		}
	}

	private var signedOutNote: String {
		if account.accountDisappeared { return "Your account was deleted. " + Self.onlyOnThisPhone }
		if account.isBackupPaused { return "You are signed out. New logs stay on this phone until you sign in again." }
		return Self.onlyOnThisPhone
	}

	private var signedOut: some View {
		Button(account.isBackupPaused ? "Sign in again" : "Back up your log", systemImage: "icloud.and.arrow.up") {
			isSigningIn = true
		}
	}

	@ViewBuilder private var signedIn: some View {
		if let name = account.profile?.name {
			LabeledContent("Name", value: name)
		}
		BackupStatus(account: account)
		Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right") { isSigningOut = true }
			.confirmationDialog("Sign out?", isPresented: $isSigningOut, titleVisibility: .visible) {
				Button("Sign out and keep the log here") { signOut(erasingLog: false) }
				Button("Sign out and delete the log here", role: .destructive) { signOut(erasingLog: true) }
			} message: {
				Text(signOutMessage)
			}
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

private struct BackupStatus: View {
	let account: Account

	var body: some View {
		VStack(alignment: .leading, spacing: 2) {
			Text(title)
			if let detail { Text(detail).font(.footnote).foregroundStyle(.secondary) }
		}
		.accessibilityElement(children: .combine)
		if canRetry {
			Button("Back up now", systemImage: "arrow.clockwise") { account.sync(downloading: true) }
		}
	}

	private var canRetry: Bool {
		switch account.backup {
		case .waitingForConnection, .failed: true
		case .running, .done: false
		}
	}

	private var title: String {
		switch account.backup {
		case .running: "Backing up"
		case .done: "Backed up"
		case .waitingForConnection: "Waiting for a connection"
		case .failed: "The last backup did not finish"
		}
	}

	private var detail: String? {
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
