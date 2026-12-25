import SwiftUI

struct StorageErrorView: View {
	let retry: () -> Void

	var body: some View {
		ContentUnavailableView {
			Label("Your log did not open", systemImage: "exclamationmark.triangle")
		} description: {
			Text("Nothing was deleted. Try again, or restart your phone. Do not delete the app, because that deletes your log.")
		} actions: {
			Button("Try again", action: retry)
				.buttonStyle(.borderedProminent)
				.controlSize(.large)
		}
	}
}

#Preview {
	StorageErrorView {}
}
