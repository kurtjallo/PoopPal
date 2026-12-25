import SwiftUI

/// Asks for the name that friends see. Sign-in and Settings use it.
struct NameForm: View {
	@State var name: String
	let onAnswer: (String) -> Void

	var body: some View {
		CardPage {
			CardGroup(note: isTooLong ? "Use at most \(DisplayName.maxLength) characters." : "Friends you add will see this name.") {
				TextField("Name", text: $name)
					.font(.cardTitle)
					// The placeholder is the only name, and it goes away with the first letter.
					.accessibilityLabel("Name")
					.textContentType(.givenName)
					.submitLabel(.done)
					.onSubmit(save)
					.cardRow()
			}
			Button("Save name", action: save)
				.buttonStyle(.main)
				.disabled(DisplayName.clean(name) == nil)
		}
		.pageBar("Your name")
	}

	private var isTooLong: Bool {
		DisplayName.clean(name) == nil
			&& name.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count > DisplayName.maxLength
	}

	private func save() {
		if let name = DisplayName.clean(name) { onAnswer(name) }
	}
}

/// Closes only after the server saved the new name. After an error, the typed name stays.
struct ChangeNameView: View {
	let account: Account
	let name: String
	@Environment(\.dismiss) private var dismiss
	@State private var isBusy = false
	@State private var errorText: String?

	var body: some View {
		NavigationStack {
			NameForm(name: name, onAnswer: save)
				.disabled(isBusy)
				.overlay { if isBusy { ProgressView().controlSize(.large) } }
				.toolbar {
					ToolbarItem(placement: .cancellationAction) {
						Button("Cancel") { dismiss() }.disabled(isBusy)
					}
				}
		}
		.tint(.action)
		.interactiveDismissDisabled(isBusy)
		.alert("The new name was not saved", isPresented: Binding { errorText != nil } set: { if !$0 { errorText = nil } }) {
		} message: {
			Text(errorText ?? "")
		}
	}

	private func save(_ name: String) {
		isBusy = true
		Task {
			defer { isBusy = false }
			do {
				try await account.changeName(name)
				dismiss()
			} catch ServerError.nameNotAllowed {
				errorText = DisplayName.notAllowed
			} catch ServerError.noConnection {
				errorText = "There is no connection. Try again later."
			} catch ServerError.signedOut {
				errorText = "You are signed out. Sign in again in Settings, and then change your name."
			} catch {
				errorText = "Something went wrong. Try again later."
			}
		}
	}
}
