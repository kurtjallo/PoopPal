import SwiftUI

/// What both people see after an invite. The screens for sending and accepting show the same words.
struct InvitePoints: View {
	var isSharingPaused = false

	var body: some View {
		point(
			"What they see", "eye",
			"How many times you pooped today, and the time of each. If there are none today, they see the time of your last poop."
				+ (isSharingPaused ? " Sharing is paused now, so this starts when you turn it on again." : "")
		)
		point("What you see", "person.2", "The same about them.")
		point("What stays private", "lock", "Shape, size, and color, unless you choose to share them. Symptoms are never shared.")
		point("You stay in control", "slider.horizontal.3", "You can share less, pause, or remove a friend at any time.")
	}

	private func point(_ title: String, _ symbol: String, _ text: String) -> some View {
		Label {
			VStack(alignment: .leading, spacing: 4) {
				Text(title).font(.headline)
				Text(text).font(.subheadline).foregroundStyle(.mutedText)
			}
		} icon: {
			Image(systemName: symbol).foregroundStyle(.action)
		}
		.accessibilityElement(children: .combine)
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
			List {
				Section {
					InvitePoints(isSharingPaused: friends.account.profile?.isSharingPaused == true)
				} header: {
					MascotView(pose: .friends)
						.frame(maxWidth: .infinity)
						.padding(.bottom, 12)
				} footer: {
					Text("The link works once and expires after 48 hours. Anyone who has it can use it, so send it to one person.")
				}
			}
			.navigationTitle("Add a friend")
			.safeAreaInset(edge: .bottom) {
				VStack(spacing: 8) {
					if friends.owner == nil {
						Text("You need an account to add a friend.").font(.footnote)
						Button("Sign in") { isSigningIn = true }.buttonStyle(.main)
					} else if link != nil {
						Text("Your link is ready. If you close this screen, you need a new one.")
							.font(.footnote)
							.multilineTextAlignment(.center)
						Button("Send the link") { isSharing = true }.buttonStyle(.main)
					} else {
						Button("Create a link", action: create).buttonStyle(.main).disabled(isBusy)
					}
				}
				.padding()
				.background(.bar)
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
