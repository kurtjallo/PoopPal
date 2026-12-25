import SwiftUI

/// What a notification says. Nothing else appears on the lock screen.
private let explanation = "A notification says only \u{201C}You have an update from\u{201D} and your friend's name."

/// Asks once, after the person has a friend. The question from iOS comes only after **Turn on**.
struct NotificationOffer: View {
	let notifications: Notifications

	var body: some View {
		if notifications.isUnanswered {
			VStack(alignment: .leading, spacing: 8) {
				Text("Know when a friend has an update?").font(.cardTitle)
				Text(explanation).font(.supporting).foregroundStyle(.mutedText)
				Button("Turn on notifications") { Task { await notifications.turnOn() } }
					.buttonStyle(.main)
				Button("Not now") { Task { await notifications.turnOff() } }
					.buttonStyle(.quiet)
			}
			.disabled(notifications.isChanging)
			.foregroundStyle(.cocoa)
			.padding(16)
			.background(.softCard, in: .rect(cornerRadius: 20))
			.padding(.vertical, 8)
		}
	}
}

struct NotificationSection: View {
	let notifications: Notifications
	let hasFriends: Bool
	@Environment(\.openURL) private var openURL

	var body: some View {
		Section {
			if notifications.isChanging {
				LabeledContent("Friend updates") { ProgressView() }.frame(minHeight: 31)
			} else {
				Toggle("Friend updates", isOn: Binding { notifications.isOn } set: { isOn in
					Task { if isOn { await notifications.turnOn() } else { await notifications.turnOff() } }
				})
				.disabled(!hasFriends && !notifications.isOn)
			}
			if notifications.isBlockedByPhone {
				Button("Open iPhone settings", systemImage: "gear") {
					if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
				}
			}
		} header: {
			Text("Notifications")
		} footer: {
			Text(note)
		}
	}

	private var note: String {
		if notifications.isBlockedByPhone { return "Your iPhone settings do not allow notifications from this app." }
		if notifications.registrationFailed { return "This phone is not connected yet. The app tries again when you open it." }
		if !hasFriends, !notifications.isOn { return "Add a friend first. " + explanation }
		return explanation
	}
}
