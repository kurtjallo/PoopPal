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
	/// For someone who turned out to be under 18.
	var isTooYoung = false
	@Environment(\.dismiss) private var dismiss
	@Environment(\.authorizationController) private var authorizationController
	@State private var step = Step.confirm
	/// Nil until the server answers.
	@State private var usesApple: Bool?
	@State private var isConfirming = false
	@State private var wholeLog = WholeLog.downloading
	@State private var isBusy = false
	@State private var errorText: String?

	var body: some View {
		NavigationStack {
			CardPage {
				switch step {
				case .confirm: confirm
				case .appleDidNotFinish: appleDidNotFinish
				case .deleted(let appleRevoked): deleted(appleRevoked)
				}
			}
			.disabled(isBusy)
			.overlay { if isBusy { ProgressView().controlSize(.large) } }
			.pageBar(isDeleted ? "Deleted" : "Delete account?")
			.toolbar {
				if !isDeleted {
					ToolbarItem(placement: .cancellationAction) {
						Button(isTooYoung ? "Not now" : "Cancel") { dismiss() }.disabled(isBusy)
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
		if isTooYoung {
			CardGroup {
				line("Accounts are for people who are 18 or over. We recommend that you delete yours. If you choose **Not now**, the app only signs you out, and your data stays on the server until you email us.")
			}
		}
		CardGroup {
			line("This deletes your account, your backup, your name, your friends, and everything else on the server, except reports that others made about you. It cannot be undone.")
			line("The log on this phone stays. You can decide about it in the next step.")
		}
		CardGroup(note: "Save a copy first if you want to keep one.") {
			switch wholeLog {
			case .downloading:
				HStack(spacing: 12) {
					ProgressView()
					Text("Getting your whole log").font(.reading)
				}
				.cardRow()
				.accessibilityElement(children: .combine)
			case .here:
				ExportLink(entries: account.store.entries)
			case .maybeIncomplete:
				line("The app could not get your whole backup. Logs from another phone may be missing here. If you delete your account now, those logs are gone for good.")
				Button("Try again") { Task { await downloadWholeLog() } }.buttonStyle(.row(.action))
				ExportLink(entries: account.store.entries)
			}
		}
		CardGroup(note: usesApple == true ? "Apple asks you to sign in once more, so the app can also cancel its Apple login." : nil) {
			Button("Delete account", role: .destructive) {
				if usesApple == true { Task { await askApple() } } else { isConfirming = true }
			}
			.buttonStyle(.row(.danger))
			.disabled(wholeLog == .downloading || usesApple == nil)
			.confirmationDialog("Delete your account?", isPresented: $isConfirming, titleVisibility: .visible) {
				Button("Delete account", role: .destructive) { Task { await delete(appleCode: nil) } }
			} message: {
				Text("This cannot be undone.")
			}
		}
	}

	@ViewBuilder private var appleDidNotFinish: some View {
		CardGroup {
			line("The Apple sign-in did not finish. You can still delete your account. You then remove the app from your Apple Account yourself.")
		}
		CardGroup {
			Button("Try the Apple sign-in again") { Task { await askApple() } }.buttonStyle(.row(.action))
			Button("Delete account anyway", role: .destructive) { Task { await delete(appleCode: nil) } }.buttonStyle(.row(.danger))
		}
	}

	@ViewBuilder private func deleted(_ appleRevoked: Bool) -> some View {
		CardGroup {
			line("Your account is deleted. If others made reports about you, those can stay on the server for up to a year.")
			if usesApple == true, !appleRevoked {
				line("The Apple login may not be cancelled. To remove it, open the Settings app, tap your name, and tap **Sign in with Apple**. If PoopPal is there, choose it, tap **Delete**, and confirm.")
			}
		}
		CardGroup(note: "If you delete the log now, there is no copy left unless you exported one.") {
			Button("Keep the log on this phone") { dismiss() }.buttonStyle(.row(.action))
			Button("Delete the log on this phone", role: .destructive, action: eraseLog).buttonStyle(.row(.danger))
		}
	}

	private func line(_ text: LocalizedStringKey) -> some View {
		Text(text).font(.reading).cardRow()
	}

	private func downloadWholeLog() async {
		wholeLog = .downloading
		// Asked again each time, because without an answer the app must assume Apple.
		usesApple = await account.usesApple()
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
		} catch ServerError.signedOut {
			errorText = "Your login ended, so the app could not delete your account. Sign in again, and then delete it. If the app then asks for your name, your account was already deleted."
		} catch {
			// The server can finish a deletion even if its answer never comes.
			errorText = "The app could not confirm that your account is deleted. Check your connection, and then try again."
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
