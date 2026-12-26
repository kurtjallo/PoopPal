import SwiftUI

/// What the server stores and who can see it. The consent screen and the Privacy screen show the same words.
/// `supabase/tests/privacy.mjs` compares them with the database.
struct PrivacyPoints: View {
	var title: String?

	var body: some View {
		CardGroup(title: title) {
			PointRow(
				title: "Your log",
				text: "Every poop and check-in, with the time, shape, size, color and its cause, and symptoms, and whether you were on your period. If you delete a log, only a random ID stays."
			)
			PointRow(
				title: "Your account",
				text: "Your name, your time zone, and your email. With Apple or Google, also an ID from Apple or Google. Apple lets you hide your real email. Google also gives us the name on your Google Account and a link to its picture. If you choose a password, we keep only a scrambled copy (a hash), not the password itself. Each login also saves the time, your IP address, and what kind of app connected."
			)
			PointRow(
				title: "Friends and safety",
				text: "Your friends, what you share with each of them, whether sharing is paused, your invites, who you block, and reports by you or about you, with the reported name."
			)
			PointRow(
				title: "Notifications",
				text: "Which new poops your friends have not been told about yet, and when our server last handled a notification about you. If you turn on notifications, also the address that Apple gives this phone for them. Apple delivers them, and they show your name to your friends."
			)
			PointRow(
				title: "What friends see",
				text: "Your name, and only what you choose for each friend. Friends never see your symptoms or your period."
			)
			PointRow(
				title: "Who else could see it",
				text: "A company called Supabase runs our server and stores all of this. The server is not locked with a key that only you have. Our team and Supabase could technically read your data."
			)
			PointRow(
				title: "Who helps you sign in",
				text: "If you use Apple or Google, that company knows that you use this app. If you use an email and password, another company delivers our emails with your codes, and it sees your email address. A company called Cloudflare first checks that you are not a robot. It gets your IP address and technical details about your phone, but not your email address or your log."
			)
			PointRow(
				title: "How to stop",
				text: "You can delete your account in Settings at any time. This deletes your data from the server, except reports about you, which can stay for up to a year. Backups and technical logs can stay for a limited time."
			)
			if let website = Website.ours { PrivacyPolicyLink(website: website) }
		}
	}
}

/// A row of a `CardGroup`.
struct PrivacyPolicyLink: View {
	let website: Website

	var body: some View {
		Link(destination: website.privacyPolicy) {
			TileLabel(title: "Privacy policy", symbol: "doc.text.fill", color: .tileTeal, opensPage: true)
		}
		.buttonStyle(.row)
	}
}

struct PrivacyView: View {
	@Environment(\.ageGroup) private var ageGroup

	var body: some View {
		CardPage {
			MascotView(mood: .privacy)
				.frame(maxWidth: .infinity, maxHeight: 190)
			CardGroup(title: "On this phone") {
				Text("Your log stays on this phone. It is not part of your iCloud backup. The app has no ads and no tracking.")
					.font(.reading)
					.cardRow()
			}
			if ageGroup == .adult { PrivacyPoints(title: "If you back up your log") }
		}
		.pageBar("Privacy", color: .blue)
	}
}

#Preview {
	NavigationStack { PrivacyView() }
}
