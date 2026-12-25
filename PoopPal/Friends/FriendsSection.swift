import SwiftUI

/// Friends on the Today screen, under your own card. Empty if this build has no server.
struct FriendsSection: View {
	@Environment(Friends.self) private var friends: Friends?
	@Environment(Notifications.self) private var notifications: Notifications?
	@Environment(\.timeZone) private var timeZone
	@State private var isInviting = false

	var body: some View {
		if let friends {
			VStack(alignment: .leading, spacing: 4) {
				if let list = friends.list, let loadedAt = friends.loadedAt, !list.isEmpty {
					Divider().overlay(.line)
					if friends.account.profile?.isSharingPaused == true { PausedNote() }
					TimelineView(.everyMinute) { _ in
						let words = FriendWords(now: .now, loadedAt: loadedAt, timeZone: timeZone)
						VStack(alignment: .leading, spacing: 0) {
							ForEach(list) { friend in
								NavigationLink(value: friend.id) {
									FriendRowView(friend: friend, words: words)
								}
								.buttonStyle(.plain)
							}
							if friends.refreshError != nil || words.now.timeIntervalSince(loadedAt) > 15 * 60 {
								note((friends.refreshError?.friendsNote.map { $0 + " " } ?? "") + "Last updated: \(words.time(loadedAt)).")
							}
						}
					}
					if let notifications { NotificationOffer(notifications: notifications) }
				} else if friends.owner != nil, friends.list == nil {
					Divider().overlay(.line)
					if let error = friends.refreshError {
						note(error.friendsNote.map { $0 + " Your friends will show here later." } ?? "Your friends could not be loaded.")
						Button("Try again") { Task { await friends.refresh() } }
							.buttonStyle(.quiet)
					} else {
						ProgressView("Loading friends")
							.frame(maxWidth: .infinity, minHeight: 60)
					}
				}
				if friends.owner == nil || friends.list != nil {
					Button("Add a friend", systemImage: "person.badge.plus") { isInviting = true }
						.buttonStyle(.quiet)
				}
			}
			.navigationDestination(for: Friend.ID.self) { FriendView(id: $0, friends: friends) }
			.sheet(isPresented: $isInviting) { InviteView(friends: friends) }
		}
	}

	private func note(_ text: String) -> some View {
		Text(text)
			.font(.footnote)
			.foregroundStyle(.mutedText)
			.padding(.vertical, 6)
	}
}

private extension ServerError {
	var friendsNote: String? { self == .noConnection ? "No connection." : nil }
}

private struct PausedNote: View {
	var body: some View {
		Label("Sharing is paused. You can change this in Settings.", systemImage: "pause.circle.fill")
			.font(.supporting)
			.foregroundStyle(.cocoa)
			.padding(14)
			.frame(maxWidth: .infinity, alignment: .leading)
			.background(.actionSoft, in: .rect(cornerRadius: 16))
			.padding(.vertical, 8)
	}
}

private struct FriendRowView: View {
	let friend: Friend
	let words: FriendWords

	var body: some View {
		HStack(spacing: 14) {
			FriendFace(friend: friend)
			VStack(alignment: .leading, spacing: 1) {
				Text(friend.name)
					.font(.cardTitle)
					.foregroundStyle(.cocoa)
				Text(words.summary(of: friend.sharing))
				if let last = words.lastTime(of: friend.sharing) { Text(last) }
			}
			.font(.supporting)
			.foregroundStyle(.mutedText)
			.frame(maxWidth: .infinity, alignment: .leading)
			Image(systemName: "chevron.forward")
				.font(.footnote.bold())
				.foregroundStyle(.mutedText)
				.accessibilityHidden(true)
		}
		.padding(.vertical, 11)
		.contentShape(.rect)
		.accessibilityElement(children: .combine)
	}
}

/// The first letter of a friend's name. VoiceOver skips it.
struct FriendFace: View {
	let friend: Friend
	@ScaledMetric(relativeTo: .title3) private var size = 46.0

	var body: some View {
		Text(friend.name.prefix(1).uppercased())
			.font(.cardTitle)
			.foregroundStyle(.cocoa)
			.frame(width: size, height: size)
			.background(friend.id.uuid.0.isMultiple(of: 2) ? AnyShapeStyle(.progressYellow.opacity(0.4)) : AnyShapeStyle(.actionSoft), in: .circle)
			.accessibilityHidden(true)
	}
}
