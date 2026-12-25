import SwiftUI

/// What both people see after an invite. The screens for sending and accepting show the same words.
struct InvitePoints: View {
	var isSharingPaused = false

	var body: some View {
		CardGroup {
			PointRow(
				title: "What they see", symbol: "eye.fill",
				text: "How many times you pooped today, and the time of each. If there are none today, they see the time of your last poop."
					+ (isSharingPaused ? " Sharing is paused now, so this starts when you turn it on again." : "")
			)
			PointRow(title: "What you see", symbol: "person.2.fill", text: "The same about them.")
			PointRow(
				title: "What stays private", symbol: "lock.fill",
				text: "Shape, size, and color, unless you choose to share them. Symptoms are never shared."
			)
			PointRow(
				title: "You stay in control", symbol: "slider.horizontal.3",
				text: "You can share less, pause, or remove a friend at any time."
			)
		}
	}
}

/// Explains sharing, creates a link, and opens the share sheet.
struct InviteView: View {
	let friends: Friends
	@Environment(\.dismiss) private var dismiss
	@State private var link: URL?
	@State private var isSharing = false
	@State private var isBusy = false
	@State private var isSigningIn = false
	@State private var errorText: String?

	var body: some View {
		NavigationStack {
			CardPage {
				MascotView(mood: .friends)
					.frame(maxWidth: .infinity, maxHeight: 170)
				InvitePoints(isSharingPaused: friends.account.profile?.isSharingPaused == true)
				Text("The link works once and expires after 48 hours. Anyone who has it can use it, so send it to one person.")
					.font(.supporting)
					.foregroundStyle(.mutedText)
			}
			.pageBar("Invite a friend")
			.bottomBar {
				if friends.owner == nil {
					Text("You need an account to add a friend.").font(.supporting)
					Button("Sign in") { isSigningIn = true }.buttonStyle(.main)
				} else if link != nil {
					Text("Your link is ready. Send it now, because the app cannot show it again.")
						.font(.supporting)
						.multilineTextAlignment(.center)
					Button("Send the link") { isSharing = true }.buttonStyle(.main)
				} else {
					Button("Create a link", action: create).buttonStyle(.main).disabled(isBusy)
				}
			}
			.overlay { if isBusy { ProgressView().controlSize(.large) } }
			.toolbar {
				ToolbarItem(placement: .cancellationAction) {
					Button(link == nil ? "Not now" : "Done") { dismiss() }
				}
			}
		}
		.tint(.action)
		.sheet(isPresented: $isSigningIn) { SignInView(account: friends.account) }
		.sheet(isPresented: $isSharing) {
			if let link { ShareSheet(link: link).presentationDetents([.medium, .large]) }
		}
		.alert("That did not work", isPresented: Binding { errorText != nil } set: { if !$0 { errorText = nil } }) {
		} message: {
			Text(errorText ?? "")
		}
	}

	private func create() {
		isBusy = true
		Task {
			defer { isBusy = false }
			do {
				link = try await friends.createInvite()
				isSharing = true
			} catch ServerError.refused {
				errorText = "You already have 10 open invites. Wait until one is used or expires."
			} catch ServerError.noConnection {
				errorText = "There is no connection. Try again later."
			} catch {
				errorText = "The link was not created. Try again later."
			}
		}
	}
}

/// `ShareLink` cannot open by itself after the link is ready.
private struct ShareSheet: UIViewControllerRepresentable {
	let link: URL

	func makeUIViewController(context: Context) -> UIActivityViewController {
		UIActivityViewController(activityItems: [link], applicationActivities: nil)
	}

	func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
