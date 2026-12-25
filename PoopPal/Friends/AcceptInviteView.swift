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
	@Environment(\.ageGroup) private var ageGroup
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
				"Ask your friend for a new link. A link works once and expires after 48 hours.",
				mood: .oops
			)
			}
		} else if ageGroup == .teen {
			message("Friends are for people who are 18 or over", "Your log stays on this phone, and nobody else sees it.")
		} else {
			message("You cannot add friends yet", "This version of the app has no accounts.")
		}
	}

	private func confirm(_ code: String, _ friends: Friends) -> some View {
		CardPage {
			Text("Someone sent you an invite. Accept it only if you know who it is from.").font(.reading)
			InvitePoints(isSharingPaused: friends.account.profile?.isSharingPaused == true)
		}
		.pageBar("Share with a friend?")
		.bottomBar {
			if friends.owner == nil {
				Text("You need an account to add a friend. After you sign in, you can still say no.")
					.font(.supporting)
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
	}

	private func done(_ friend: Friend?) -> some View {
		message(
			friend.map { "You and \($0.name) are friends" } ?? "You are friends",
			"Tap your friend on the Friends tab to change what you share."
		)
	}

	private func message(_ title: String, _ text: String, mood: MascotView.Mood = .friends) -> some View {
		CardPage {
			VStack(spacing: 14) {
				MascotView(mood: mood).frame(height: 240)
				Text(title).font(.screenTitle).accessibilityAddTraits(.isHeader)
				Text(text).font(.reading).foregroundStyle(.mutedText)
			}
			.multilineTextAlignment(.center)
			.frame(maxWidth: .infinity)
			.padding(.top, 24)
		}
		.bottomBar { Button("Done") { dismiss() }.buttonStyle(.main) }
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
