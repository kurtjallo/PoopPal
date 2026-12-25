import SwiftUI

struct StorageErrorView: View {
	let retry: () -> Void

	var body: some View {
		ScrollView {
			VStack(spacing: 16) {
				MascotView(mood: .oops).frame(height: 280)
				Text("Your log did not open").font(.screenTitle).accessibilityAddTraits(.isHeader)
				Text("Nothing was deleted. Try again, or restart your phone. Do not delete the app, because that deletes your log.")
					.font(.reading)
					.foregroundStyle(.mutedText)
				Button("Try again", action: retry).buttonStyle(.main).padding(.top, 8)
			}
			.multilineTextAlignment(.center)
			.foregroundStyle(.cocoa)
			.padding(22)
		}
		.background(.screen)
	}
}

#Preview {
	StorageErrorView {}
}
