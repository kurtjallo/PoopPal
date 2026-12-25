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
		List {
			Section {
				PrivacyPoints()
			} header: {
				Text("Nothing is sent until you continue.")
					.textCase(nil)
			} footer: {
				if logCount > 0 {
					Text("\(logCount == 1 ? "The log" : "All \(logCount) logs") on this phone will be added to your account.")
				}
			}
		}
		.navigationTitle("Back up your log?")
		.safeAreaInset(edge: .bottom) {
			VStack(spacing: 8) {
				Text("If you continue, you agree that we store this data for you.")
					.font(.footnote)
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
			.padding()
			.background(.bar)
		}
	}
}

private struct NameStep: View {
	@State var name: String
	let onAnswer: (String) -> Void

	var body: some View {
		Form {
			Section {
				TextField("Name", text: $name)
					.textContentType(.givenName)
					.submitLabel(.done)
					.onSubmit(save)
			} footer: {
				Text("Friends you add will see this name. Use 1 to \(DisplayName.maxLength) characters.")
			}
			Button("Continue", action: save)
				.buttonStyle(.main)
				.disabled(DisplayName.clean(name) == nil)
				.listRowInsets(EdgeInsets())
				.listRowBackground(Color.clear)
		}
		.navigationTitle("What is your name?")
	}

	private func save() {
		if let name = DisplayName.clean(name) { onAnswer(name) }
	}
}

private struct ReplaceLogStep: View {
	let entries: [LogEntry]
	let waitingCount: Int
	let onReplace: () -> Void
	@State private var isConfirming = false

	var body: some View {
		List {
			Section {
				Text("The log on this phone belongs to another account. To keep it private, the app will not add it to yours.")
				if waitingCount > 0 {
					Text("\(waitingCount == 1 ? "1 change is" : "\(waitingCount) changes are") not in the other account's backup yet.")
				}
			}
			Section {
				ExportLink(entries: entries)
				Button("Delete the log on this phone and continue", role: .destructive) { isConfirming = true }
					.confirmationDialog("Delete the log on this phone?", isPresented: $isConfirming, titleVisibility: .visible) {
						Button("Delete the log", role: .destructive, action: onReplace)
					} message: {
						Text("The other account's backup does not change.")
					}
			} footer: {
				Text("Tap Not now to keep the log and stay signed out.")
			}
		}
		.navigationTitle("Another account's log")
		.navigationBarTitleDisplayMode(.inline)
	}
}
