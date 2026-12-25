import SwiftUI

/// What a backup stores and who can see it. The consent screen and the Privacy screen show the same words.
struct PrivacyPoints: View {
	var title: String?

	var body: some View {
		CardGroup(title: title) {
			PointRow(
				title: "What is stored", symbol: "externaldrive.fill",
				text: "Your poops and check-ins, with the time, shape, size, color and its cause, and symptoms. Also your name, your time zone, and the email that Apple gives us. You can hide your real email. If you turn on notifications, also the address that Apple gives this phone for them."
			)
			PointRow(
				title: "What friends see", symbol: "person.2.fill",
				text: "Only what you choose for each friend. Friends never see your symptoms."
			)
			PointRow(
				title: "What our team could see", symbol: "eye.fill",
				text: "The server is not locked with a key that only you have. Our team and our hosting company could technically read your data."
			)
			PointRow(
				title: "How to stop", symbol: "trash.fill",
				text: "You can delete your account and everything on the server in Settings at any time."
			)
		}
	}
}

struct PrivacyView: View {
	var body: some View {
		CardPage {
			MascotView(mood: .privacy)
				.frame(maxWidth: .infinity, maxHeight: 190)
			CardGroup(title: "On this phone") {
				Text("Your log stays on this phone. It is not part of your iCloud backup. The app has no ads and no tracking.")
					.font(.reading)
					.cardRow()
			}
			PrivacyPoints(title: "If you back up your log")
		}
		.pageBar("Privacy", color: .blue)
	}
}

#Preview {
	NavigationStack { PrivacyView() }
}
