import SwiftUI

/// What a notification says. Nothing else appears on the lock screen.
private let explanation = "A notification says only \u{201C}You have an update from\u{201D} and your friend's name."

/// Asks once, after the person has a friend. The question from iOS comes only after **Turn on**.
struct NotificationOffer: View {
	let notifications: Notifications

	var body: some View {
		if notifications.isUnanswered {
			VStack(alignment: .leading, spacing: 10) {
				Text("Know when a friend has an update?").font(.heading).accessibilityAddTraits(.isHeader)
				Text(explanation).font(.supporting).foregroundStyle(.mutedText)
				Button("Turn on notifications") { Task { await notifications.turnOn() } }
					.buttonStyle(.main)
				Button("Not now") { Task { await notifications.turnOff() } }
					.buttonStyle(.quiet)
			}
			.disabled(notifications.isChanging)
			.foregroundStyle(.cocoa)
			.padding(16)
			.chunky(.sun)
		}
	}
}

struct NotificationSection: View {
	let notifications: Notifications
	let hasFriends: Bool
	@Environment(\.openURL) private var openURL

	var body: some View {
		CardGroup(note: note) {
			if notifications.isChanging {
				LabeledContent { ProgressView() } label: { label }.cardRow()
			} else {
				Toggle(isOn: Binding { notifications.isOn } set: { isOn in
					Task { if isOn { await notifications.turnOn() } else { await notifications.turnOff() } }
				}) { label }
				.tint(.actionFill)
				.disabled(!hasFriends && !notifications.isOn)
				.cardRow()
			}
			if notifications.isBlockedByPhone {
				Button {
					if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
				} label: {
					TileLabel(title: "Open iPhone settings", symbol: "gearshape.fill", color: .headerPurple)
				}
				.buttonStyle(.row)
			}
		}
	}

	private var label: some View {
		TileLabel(title: "Friend updates", symbol: "bell.fill", color: .tilePink)
	}

	private var note: String {
		if notifications.isBlockedByPhone { return "Your iPhone settings do not allow notifications from this app." }
		if notifications.registrationFailed { return "This phone is not connected yet. The app tries again when you open it." }
		if !hasFriends, !notifications.isOn { return "Add a friend first. " + explanation }
		return explanation
	}
}
