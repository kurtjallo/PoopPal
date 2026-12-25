import SwiftUI

struct FriendsView: View {
	/// Nil if this build has no server.
	@Environment(Friends.self) private var friends: Friends?
	@Environment(\.dynamicTypeSize) private var textSize

	var body: some View {
		HeaderPage(color: .teal, hasTiles: !textSize.isAccessibilitySize) { space in
			if textSize.isAccessibilitySize {
				TabTitle(title: AppTab.friends.title)
			} else {
				MascotHeader(mood: .friends, height: space.page * 0.42)
					.accessibilityElement()
					.accessibilityLabel(AppTab.friends.title)
					.accessibilityAddTraits(.isHeader)
			}
		} content: {
			VStack(alignment: .leading, spacing: 14) {
				if let friends {
					FriendCards(friends: friends)
				} else {
					FriendsLine("This version of the app cannot add friends yet. Your log works without them.")
				}
			}
			.padding(.horizontal, 22)
			.padding(.vertical, 20)
		}
		.refreshable { await friends?.refresh() }
		.navigationDestination(for: Friend.ID.self) { id in
			if let friends { FriendView(id: id, friends: friends) }
		}
	}
}

/// One sentence in place of the friends.
private struct FriendsLine: View {
	let text: String

	init(_ text: String) { self.text = text }

	var body: some View {
		Text(text)
			.font(.reading)
			.foregroundStyle(.mutedText)
			.multilineTextAlignment(.center)
			.frame(maxWidth: .infinity)
			.padding(.vertical, 6)
	}
}

private struct FriendCards: View {
	let friends: Friends
	@Environment(Notifications.self) private var notifications: Notifications?
	@Environment(\.timeZone) private var timeZone
	@State private var isInviting = false

	var body: some View {
		VStack(alignment: .leading, spacing: 14) { cards }
			// Not on the button, which goes away while the friends load after a sign-in from the invite.
			.sheet(isPresented: $isInviting) { InviteView(friends: friends) }
	}

	@ViewBuilder private var cards: some View {
		if friends.owner == nil || friends.list != nil {
			Button("Invite a friend") { isInviting = true }
				.buttonStyle(.main)
				.padding(.bottom, 4)
		}
		if friends.owner == nil {
			FriendsLine("You need an account to add friends. Your log works without one.")
		} else if let list = friends.list, let loadedAt = friends.loadedAt {
			if friends.account.profile?.isSharingPaused == true { PausedNote() }
			if list.isEmpty { FriendsLine("Send a private link to someone you trust. You choose what they see.") }
			TimelineView(.everyMinute) { _ in
				let words = FriendWords(now: .now, loadedAt: loadedAt, timeZone: timeZone)
				VStack(alignment: .leading, spacing: 14) {
					ForEach(list) { friend in
						NavigationLink(value: friend.id) { FriendCard(friend: friend, words: words) }
							.buttonStyle(.card())
					}
					if !list.isEmpty, friends.refreshError != nil || words.now.timeIntervalSince(loadedAt) > 15 * 60 {
						Text((friends.refreshError?.friendsNote.map { $0 + " " } ?? "") + "Last updated: \(words.time(loadedAt)).")
							.font(.supporting)
							.foregroundStyle(.mutedText)
							.frame(maxWidth: .infinity)
					}
				}
			}
			if !list.isEmpty, let notifications { NotificationOffer(notifications: notifications) }
		} else if let error = friends.refreshError {
			FriendsLine(error.friendsNote.map { $0 + " Your friends will show here later." } ?? "Your friends could not be loaded.")
			Button("Try again") { Task { await friends.refresh() } }
				.buttonStyle(.outline)
		} else {
			ProgressView("Loading friends")
				.font(.reading)
				.frame(maxWidth: .infinity, minHeight: 60)
		}
	}
}

private extension ServerError {
	var friendsNote: String? { self == .noConnection ? "No connection." : nil }
}

private struct PausedNote: View {
	@Environment(\.dynamicTypeSize) private var textSize

	var body: some View {
		HStack(spacing: 14) {
			if !textSize.isAccessibilitySize { IconTile(symbol: "pause.fill", color: .tileTeal) }
			Text("Sharing is paused. You can change this in Settings.")
				.font(.supporting)
				.frame(maxWidth: .infinity, alignment: .leading)
		}
		.padding(14)
		.chunky(.selected)
	}
}

private struct FriendCard: View {
	let friend: Friend
	let words: FriendWords

	@Environment(\.dynamicTypeSize) private var textSize

	var body: some View {
		let today = words.countAndTimes(of: friend.sharing)
		let layout = textSize.isAccessibilitySize
			? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
			: AnyLayout(HStackLayout(spacing: 14))
		layout {
			FriendFace(friend: friend)
			VStack(alignment: .leading, spacing: 2) {
				Text(friend.name)
				Group {
					Text(today?.times ?? words.summary(of: friend.sharing))
					if let last = words.lastTime(of: friend.sharing) { Text(last) }
				}
				.font(.supporting)
				.foregroundStyle(.mutedText)
			}
			.multilineTextAlignment(.leading)
			.frame(maxWidth: .infinity, alignment: .leading)
			if let today {
				Text(today.count)
					.font(.screenTitle)
					.foregroundStyle(.action)
			}
		}
		.padding(.horizontal, 16)
		.padding(.vertical, 12)
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(
			[friend.name, words.summary(of: friend.sharing), words.lastTime(of: friend.sharing)].compactMap(\.self).joined(separator: ", ")
		)
	}
}

/// The first letter of a friend's name. VoiceOver skips it.
struct FriendFace: View {
	let friend: Friend
	@ScaledMetric(relativeTo: .title3) private var size = 54.0

	private static let colors = [Color.headerYellow, .facePink, .faceLilac, .headerBlue]

	var body: some View {
		Text(friend.name.prefix(1).uppercased())
			.font(.heading)
			.foregroundStyle(.onHeader)
			.frame(width: size, height: size)
			.background(Self.colors[Int(friend.id.uuid.0) % Self.colors.count], in: .circle)
			.accessibilityHidden(true)
	}
}
