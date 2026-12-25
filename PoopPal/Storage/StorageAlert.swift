import SwiftUI

/// A change to the log that failed. The screen stays as it was, because the store did not change.
enum FailedChange {
	case save, delete

	var title: String {
		switch self {
		case .save: "That did not save"
		case .delete: "That was not deleted"
		}
	}
}

extension View {
	func storageAlert(_ failure: Binding<FailedChange?>) -> some View {
		alert(
			failure.wrappedValue?.title ?? "",
			isPresented: Binding(get: { failure.wrappedValue != nil }, set: { if !$0 { failure.wrappedValue = nil } })
		) {
			Button("OK") {}
		} message: {
			Text("Your log did not change. Try again.")
		}
	}
}
