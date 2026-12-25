import SwiftUI

/// What a backup stores and who can see it. The consent screen and the Privacy screen show the same words.
struct PrivacyPoints: View {
	var body: some View {
		point(
			"What is stored", "externaldrive",
			"Your poops and check-ins, with the time, shape, size, color and its cause, and symptoms. Also your name, your time zone, and the email that Apple gives us. You can hide your real email. If you turn on notifications, also the address that Apple gives this phone for them."
		)
		point(
			"What friends see", "person.2",
			"Only what you choose for each friend. Friends never see your symptoms."
		)
		point(
			"What our team could see", "eye",
			"The server is not locked with a key that only you have. Our team and our hosting company could technically read your data."
		)
		point(
			"How to stop", "trash",
			"You can delete your account and everything on the server in Settings at any time."
		)
	}

	private func point(_ title: String, _ symbol: String, _ text: String) -> some View {
		Label {
			VStack(alignment: .leading, spacing: 4) {
				Text(title).font(.headline)
				Text(text).font(.subheadline).foregroundStyle(.secondary)
			}
		} icon: {
			Image(systemName: symbol).foregroundStyle(.tint)
		}
		.accessibilityElement(children: .combine)
	}
}

struct PrivacyView: View {
	var body: some View {
		List {
			Section("On this phone") {
				Text("Your log stays on this phone. It is not part of your iCloud backup. The app has no ads and no tracking.")
			}
			Section("If you back up your log") {
				PrivacyPoints()
			}
		}
		.navigationTitle("Privacy")
		.navigationBarTitleDisplayMode(.inline)
	}
}

#Preview {
	NavigationStack { PrivacyView() }
}
