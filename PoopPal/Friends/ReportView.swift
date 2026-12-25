import SwiftUI

struct ReportView: View {
	/// The same rule as the server.
	nonisolated static let maxLength = 500

	let friend: Friend
	let friends: Friends
	@Environment(\.dismiss) private var dismiss
	@State private var reason = ""
	@State private var isBusy = false
	@State private var isSent = false
	@State private var isBlocking = false
	@State private var errorText: String?

	var body: some View {
		NavigationStack {
			CardPage {
				if isSent { sent } else { form }
			}
			.disabled(isBusy)
			.overlay { if isBusy { ProgressView().controlSize(.large) } }
			.pageBar(isSent ? "Report sent" : "Report \(friend.name)")
			.toolbar {
				ToolbarItem(placement: .cancellationAction) {
					Button(isSent ? "Done" : "Cancel") { dismiss() }.disabled(isBusy)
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

	private var trimmed: String { reason.trimmingCharacters(in: .whitespacesAndNewlines) }

	/// Postgres counts code points. One emoji can be several.
	private var length: Int { trimmed.unicodeScalars.count }

	@ViewBuilder private var form: some View {
		CardGroup(note: length > Self.maxLength
			? "Use at most \(Self.maxLength) characters. You have \(length)."
			: "Our team reads your report. \(friend.name) is not told. If someone is in danger, contact the police first."
		) {
			TextField("What happened?", text: $reason, axis: .vertical)
				.font(.reading)
				.lineLimit(4...10)
				// The placeholder is the only name, and it goes away with the first letter.
				.accessibilityLabel("What happened?")
				.cardRow()
		}
		Button("Send report") {
			run("Your report was not sent.") {
				try await friends.report(friend, reason: trimmed)
				isSent = true
			}
		}
		.buttonStyle(.main)
		.disabled(!(1...Self.maxLength).contains(length))
	}

	@ViewBuilder private var sent: some View {
		CardGroup {
			Text("Thank you. Our team will look at it.").font(.reading).cardRow()
			Text("\(friend.name) is still in your friend list.").font(.reading).cardRow()
		}
		CardGroup {
			Button("Block \(friend.name) too", role: .destructive) { isBlocking = true }
				.buttonStyle(.row(.danger))
				.confirmationDialog("Block \(friend.name)?", isPresented: $isBlocking, titleVisibility: .visible) {
					Button("Block", role: .destructive) {
						run("\(friend.name) was not blocked.") {
							try await friends.block(friend)
							dismiss()
						}
					}
				} message: {
					Text("You both stop seeing each other's poops, and you cannot add each other again.")
				}
		}
	}

	private func run(_ failure: String, _ step: @escaping () async throws -> Void) {
		isBusy = true
		Task {
			defer { isBusy = false }
			do {
				try await step()
			} catch ServerError.refused {
				errorText = failure + " You can send 10 reports a day. Try again tomorrow."
			} catch ServerError.noConnection {
				errorText = failure + " There is no connection. Try again later."
			} catch {
				errorText = failure + " Try again later."
			}
		}
	}
}
