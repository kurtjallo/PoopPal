import AuthenticationServices
import SwiftUI

/// Asks for consent, signs in, and then asks whatever else is needed. Closing it leaves you signed out.
struct SignInView: View {
	let account: Account
	@Environment(\.dismiss) private var dismiss
	@State private var isBusy = false
	@State private var errorText: String?

	var body: some View {
		NavigationStack {
			Group {
				switch account.question {
				case nil: ConsentStep(logCount: account.store.entries.count, onLogin: signIn, onFailure: showAppleError)
				case .name(let suggestion): NameStep(name: suggestion, onAnswer: saveName)
				case .replaceLog: ReplaceLogStep(entries: account.store.entries, waitingCount: account.waitingCount, onReplace: replaceLog)
				case .keepLog: ReplaceLogStep(entries: account.store.entries, waitingCount: account.waitingCount, onReplace: replaceLog, onKeep: keepLog)
				}
			}
			.disabled(isBusy)
			.overlay { if isBusy { ProgressView().controlSize(.large) } }
			.toolbar {
				ToolbarItem(placement: .cancellationAction) {
					Button("Not now", action: cancel).disabled(isBusy)
				}
			}
		}
		.tint(.action)
		.interactiveDismissDisabled(isBusy || account.question != nil)
		.alert("That did not work", isPresented: Binding { errorText != nil } set: { if !$0 { errorText = nil } }) {
		} message: {
			Text(errorText ?? "")
		}
	}

	private func signIn(_ login: AppleLogin) {
		run { try await account.signIn(with: login) }
	}

	private func saveName(_ name: String) {
		run { try await account.answerName(name) }
	}

	private func replaceLog() {
		run { try account.answerReplaceLog() }
	}

	private func keepLog() {
		run { try account.answerKeepLog() }
	}

	private func cancel() {
		Task {
			await account.cancelSignIn()
			dismiss()
		}
	}

	private func showAppleError(_ error: any Error) {
		if (error as? ASAuthorizationError)?.code == .canceled { return }
		errorText = "Apple did not finish the sign-in. Check that you are signed in to your Apple Account in the Settings app, and then try again."
	}

	private func run(_ step: @escaping () async throws -> Void) {
		isBusy = true
		Task {
			defer { isBusy = false }
			do {
				try await step()
				if account.phase == .signedIn { dismiss() }
			} catch ServerError.noConnection {
				errorText = "There is no connection. Your log is safe on this phone. Try again later."
			} catch {
				errorText = "Something went wrong. Your log is safe on this phone. Try again later."
			}
		}
	}
}

private struct ConsentStep: View {
	let logCount: Int
	let onLogin: (AppleLogin) -> Void
	let onFailure: (any Error) -> Void
	@Environment(\.colorScheme) private var colorScheme
	@State private var nonce = Nonce()

	var body: some View {
		CardPage {
			MascotView(mood: .privacy)
				.frame(maxWidth: .infinity, maxHeight: 150)
			Text("Nothing is sent until you continue.").font(.heading).accessibilityAddTraits(.isHeader)
			PrivacyPoints()
			if logCount > 0 {
				Text("\(logCount == 1 ? "The log" : "All \(logCount) logs") on this phone will be added to your account.")
					.font(.reading)
			}
		}
		.pageBar("Backup")
		.bottomBar {
			Text("If you continue, you agree that we store this data for you.")
				.font(.supporting)
				.multilineTextAlignment(.center)
			SignInWithAppleButton(.continue) { request in
				nonce = Nonce()
				request.prepareSignIn(nonce)
			} onCompletion: { result in
				switch result {
				case .success(let authorization):
					if let login = AppleLogin(authorization, nonce: nonce) {
						onLogin(login)
					} else {
						onFailure(ServerError.unavailable)
					}
				case .failure(let error): onFailure(error)
				}
			}
			.signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
			.id(colorScheme)
			.frame(height: 52)
		}
	}
}

private struct NameStep: View {
	@State var name: String
	let onAnswer: (String) -> Void

	var body: some View {
		CardPage {
			CardGroup(note: "Friends you add will see this name. Use 1 to \(DisplayName.maxLength) characters.") {
				TextField("Name", text: $name)
					.font(.cardTitle)
					.textContentType(.givenName)
					.submitLabel(.done)
					.onSubmit(save)
					.cardRow()
			}
			Button("Continue", action: save)
				.buttonStyle(.main)
				.disabled(DisplayName.clean(name) == nil)
		}
		.pageBar("Your name")
	}

	private func save() {
		if let name = DisplayName.clean(name) { onAnswer(name) }
	}
}

private struct ReplaceLogStep: View {
	let entries: [LogEntry]
	let waitingCount: Int
	let onReplace: () -> Void
	/// Nil if the log cannot be this person's.
	var onKeep: (() -> Void)?
	@State private var isConfirming = false

	var body: some View {
		CardPage {
			CardGroup {
				Text(onKeep == nil
					? "The log on this phone belongs to another account. To keep it private, the app will not add it to yours."
					: "The log on this phone belongs to an account that someone asked to delete on this phone. Add it to your account only if it is your log.")
					.font(.reading)
					.cardRow()
				if waitingCount > 0 {
					Text("\(waitingCount == 1 ? "1 change is" : "\(waitingCount) changes are") not in the other account's backup yet.")
						.font(.reading)
						.cardRow()
				}
			}
			CardGroup(note: "Tap Not now to keep the log and stay signed out.") {
				if let onKeep {
					Button("It is my log. Add it to my account", action: onKeep).buttonStyle(.row(.action))
				}
				ExportLink(entries: entries)
				Button("Delete the log on this phone and continue", role: .destructive) { isConfirming = true }
					.buttonStyle(.row(.danger))
					.confirmationDialog("Delete the log on this phone?", isPresented: $isConfirming, titleVisibility: .visible) {
						Button("Delete the log", role: .destructive, action: onReplace)
					} message: {
						Text("The other account's backup does not change.")
					}
			}
		}
		.pageBar(onKeep == nil ? "Not your log" : "Is this your log?")
	}
}
