import AuthenticationServices
import SwiftUI

struct DeleteAccountView: View {
	private enum Step {
		case confirm
		/// Apple's sheet did not finish. The account can still be deleted.
		case appleDidNotFinish
		case deleted(appleRevoked: Bool)
	}

	/// Deleting the account deletes the only copy of logs that are not on this phone yet.
	private enum WholeLog {
		case downloading, here, maybeIncomplete
	}

	let account: Account
	@Environment(\.dismiss) private var dismiss
	@Environment(\.authorizationController) private var authorizationController
	@State private var step = Step.confirm
	@State private var wholeLog = WholeLog.downloading
	@State private var isBusy = false
	@State private var errorText: String?

	var body: some View {
		NavigationStack {
			List {
				switch step {
				case .confirm: confirm
				case .appleDidNotFinish: appleDidNotFinish
				case .deleted(let appleRevoked): deleted(appleRevoked)
				}
			}
			.disabled(isBusy)
			.overlay { if isBusy { ProgressView().controlSize(.large) } }
			.navigationTitle(isDeleted ? "Deleted" : "Delete?")
			.toolbar {
				if !isDeleted {
					ToolbarItem(placement: .cancellationAction) {
						Button("Cancel") { dismiss() }.disabled(isBusy)
					}
				}
			}
		}
		.task { await downloadWholeLog() }
		.tint(.action)
		.interactiveDismissDisabled(isBusy)
		.alert("That did not work", isPresented: Binding { errorText != nil } set: { if !$0 { errorText = nil } }) {
		} message: {
			Text(errorText ?? "")
		}
	}

	private var isDeleted: Bool {
		if case .deleted = step { true } else { false }
	}

	@ViewBuilder private var confirm: some View {
		Section {
			Text("This deletes your account, your backup, your name, your friends, and everything else on the server. It cannot be undone.")
			Text("The log on this phone stays. You can decide about it in the next step.")
		}
		Section {
			switch wholeLog {
			case .downloading:
				HStack(spacing: 12) {
					ProgressView()
					Text("Getting your whole log")
				}
				.accessibilityElement(children: .combine)
			case .here:
				ExportLink(entries: account.store.entries)
			case .maybeIncomplete:
				Text("The app could not get your whole backup. Logs from another phone may be missing here. If you delete your account now, those logs are gone for good.")
				Button("Try again") { Task { await downloadWholeLog() } }
				ExportLink(entries: account.store.entries)
			}
		} footer: {
			Text("Save a copy first if you want to keep one.")
		}
		Section {
			Button("Delete account", role: .destructive) { Task { await askApple() } }
				.disabled(wholeLog == .downloading)
		} footer: {
			Text("Apple asks you to sign in once more, so the app can also cancel its Apple login.")
		}
	}

	@ViewBuilder private var appleDidNotFinish: some View {
		Section {
			Text("The Apple sign-in did not finish. You can still delete your account. You then remove the app from your Apple Account yourself.")
		}
		Section {
			Button("Try the Apple sign-in again") { Task { await askApple() } }
			Button("Delete account anyway", role: .destructive) { Task { await delete(appleCode: nil) } }
		}
	}

	@ViewBuilder private func deleted(_ appleRevoked: Bool) -> some View {
		Section {
			Text("Your account is deleted, with everything it had on the server.")
			if !appleRevoked {
				Text("The Apple login is not cancelled. To remove it, open the Settings app, tap your name, tap **Sign in with Apple**, and then choose PoopPal.")
			}
		}
		Section {
			Button("Keep the log on this phone") { dismiss() }
			Button("Delete the log on this phone", role: .destructive, action: eraseLog)
		} footer: {
			Text("If you delete the log now, there is no copy left unless you exported one.")
		}
	}

	private func downloadWholeLog() async {
		wholeLog = .downloading
		wholeLog = await account.downloadWholeLog() ? .here : .maybeIncomplete
	}

	private func askApple() async {
		isBusy = true
		defer { isBusy = false }
		do {
			let request = ASAuthorizationAppleIDProvider().createRequest()
			guard
				case .appleID(let credential) = try await authorizationController.performRequest(request),
				let code = credential.authorizationCode
			else {
				step = .appleDidNotFinish
				return
			}
			await delete(appleCode: String(decoding: code, as: UTF8.self))
		} catch {
			step = .appleDidNotFinish
		}
	}

	private func delete(appleCode: String?) async {
		isBusy = true
		defer { isBusy = false }
		do {
			step = .deleted(appleRevoked: try await account.deleteAccount(appleCode: appleCode))
		} catch ServerError.noConnection {
			errorText = "There is no connection, so your account was not deleted. Try again later."
		} catch ServerError.signedOut {
			errorText = "Your login expired, so your account was not deleted. Sign in again, and then delete it."
		} catch {
			errorText = "Your account was not deleted. Try again later."
		}
	}

	private func eraseLog() {
		do {
			try account.store.eraseLog()
			dismiss()
		} catch {
			errorText = "The log on this phone was not deleted. Try again."
		}
	}
}
