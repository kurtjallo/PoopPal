import SwiftUI

/// Opens after a tap on an invite link. Nothing is accepted until the person agrees.
struct AcceptInviteView: View {
	private enum Step {
		case confirm
		case done(Friend?)
		case failed
	}

	let invite: OpenedInvite
	/// Nil if this build has no server.
	let friends: Friends?
	@Environment(\.dismiss) private var dismiss
	@State private var step = Step.confirm
	@State private var isBusy = false
	@State private var isSigningIn = false
	@State private var errorText: String?

	var body: some View {
		NavigationStack {
			content
				.overlay { if isBusy { ProgressView().controlSize(.large) } }
				.toolbar {
					if case .code = invite, case .confirm = step, friends != nil {
						ToolbarItem(placement: .cancellationAction) {
							Button("Not now") { dismiss() }.disabled(isBusy)
						}
					}
				}
		}
		.tint(.action)
		.interactiveDismissDisabled(isBusy)
		.alert("That did not work", isPresented: Binding { errorText != nil } set: { if !$0 { errorText = nil } }) {
		} message: {
			Text(errorText ?? "")
		}
	}

	@ViewBuilder private var content: some View {
		if let friends {
			switch (invite, step) {
			case (.code(let code), .confirm): confirm(code, friends)
			case (_, .done(let friend)): done(friend)
			case (.broken, _), (_, .failed): message(
				"This invite does not work",
				"Ask your friend for a new link. A link works once and expires after 48 hours."
			)
			}
		} else {
			message("You cannot add friends yet", "This version of the app has no accounts. Your log still works.")
		}
	}

	private func confirm(_ code: String, _ friends: Friends) -> some View {
		List {
			Section {
				InvitePoints(isSharingPaused: friends.account.profile?.isSharingPaused == true)
			} header: {
				Text("Someone sent you an invite. Accept it only if you know who it is from.").textCase(nil)
			}
		}
		.navigationTitle("Share with a friend?")
		.navigationBarTitleDisplayMode(.inline)
		.safeAreaInset(edge: .bottom) {
			VStack(spacing: 8) {
				if friends.owner == nil {
					Text("You need an account to add a friend. After you sign in, you can still say no.")
						.font(.footnote)
						.multilineTextAlignment(.center)
					Button("Sign in") { isSigningIn = true }
						.buttonStyle(.main)
						.sheet(isPresented: $isSigningIn) { SignInView(account: friends.account) }
				} else {
					Button("Add friend") { accept(code, friends) }
						.buttonStyle(.main)
						.disabled(isBusy)
				}
			}
			.padding()
			.background(.bar)
		}
	}

	private func done(_ friend: Friend?) -> some View {
		message(
			friend.map { "You and \($0.name) are friends" } ?? "You are friends",
			"Tap your friend on the Today screen to change what you share."
		)
	}

	private func message(_ title: String, _ text: String) -> some View {
		VStack(spacing: 12) {
			Spacer()
			Text(title).font(.screenTitle).accessibilityAddTraits(.isHeader)
			Text(text).font(.supporting).foregroundStyle(.mutedText)
			Spacer()
			Button("Done") { dismiss() }.buttonStyle(.main)
		}
		.multilineTextAlignment(.center)
		.foregroundStyle(.cocoa)
		.padding(22)
		.frame(maxWidth: .infinity)
	}

	private func accept(_ code: String, _ friends: Friends) {
		isBusy = true
		Task {
			defer { isBusy = false }
			do {
				step = .done(try await friends.accept(code: code))
			} catch ServerError.refused {
				step = .failed
			} catch ServerError.noConnection {
				errorText = "There is no connection. Try again."
			} catch ServerError.signedOut {
				errorText = "Your login expired. Sign in again, and then accept the invite."
			} catch {
				errorText = "The invite was not accepted. Try again later."
			}
		}
	}
}
