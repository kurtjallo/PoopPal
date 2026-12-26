import SwiftUI

struct FriendView: View {
	let id: UUID
	let friends: Friends
	@Environment(\.dismiss) private var dismiss

	var body: some View {
		Group {
			if let friend = friends.friend(id), let loadedAt = friends.loadedAt {
				FriendDetails(friend: friend, loadedAt: loadedAt, friends: friends)
			} else {
				ContentUnavailableView("Not in your friend list", systemImage: "person.slash")
			}
		}
		.onChange(of: friends.friend(id) == nil) { _, isGone in
			if isGone { dismiss() }
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		.background(.screen)
		.pageBar(friends.friend(id)?.name ?? "Friend", color: .teal)
		.tint(.action)
	}
}

private struct FriendDetails: View {
	private enum Question {
		case remove, block
	}

	let friend: Friend
	let loadedAt: Date
	let friends: Friends
	@Environment(\.timeZone) private var timeZone
	@State private var question: Question?
	@State private var isReporting = false
	@State private var isBusy = false
	@State private var errorText: String?

	var body: some View {
		CardPage {
			CardGroup(title: "What \(friend.name) shares with you", note: updateNote) {
				TimelineView(.everyMinute) { _ in
					TheirPoops(friend: friend, words: FriendWords(now: .now, loadedAt: loadedAt, timeZone: timeZone))
				}
				.cardRow()
			}
			CardGroup(title: "What you share with \(friend.name)", note: levelFooter) {
				ForEach(ShareLevel.allCases, id: \.self, content: levelRow)
			}
			CardGroup {
				Button { question = .remove } label: {
					TileLabel(title: "Remove friend", symbol: "person.fill.badge.minus", color: .tileOrange)
				}
				Button { isReporting = true } label: {
					TileLabel(title: "Report", symbol: "exclamationmark.bubble.fill", color: .headerPurple)
				}
				Button { question = .block } label: {
					TileLabel(title: "Block", symbol: "hand.raised.fill", color: .tilePink)
				}
			}
			.buttonStyle(.row)
		}
		.disabled(isBusy)
		.overlay { if isBusy { ProgressView().controlSize(.large) } }
		.refreshable { await friends.refresh() }
		.confirmationDialog("Remove \(friend.name)?", isPresented: asking(.remove), titleVisibility: .visible) {
			Button("Remove friend", role: .destructive) { leave("\(friend.name) was not removed.") { try await friends.remove(friend) } }
		} message: {
			Text("You both stop seeing each other's poops. \(friend.name) is not told. To be friends again, one of you needs a new invite. Your other open invite links stop working.")
		}
		.confirmationDialog("Block \(friend.name)?", isPresented: asking(.block), titleVisibility: .visible) {
			Button("Report first") { isReporting = true }
			Button("Block", role: .destructive) { leave("\(friend.name) was not blocked.") { try await friends.block(friend) } }
		} message: {
			Text("You both stop seeing each other's poops, and you cannot add each other again. \(friend.name) is not told. Your other open invite links stop working. After a block, you cannot report them here.")
		}
		.sheet(isPresented: $isReporting) { ReportView(friend: friend, friends: friends) }
		.alert("That did not work", isPresented: Binding { errorText != nil } set: { if !$0 { errorText = nil } }) {
		} message: {
			Text(errorText ?? "")
		}
	}

	private var updateNote: String? {
		if friends.refreshError == nil { return nil }
		return "Last updated: \(FriendWords(now: .now, loadedAt: loadedAt, timeZone: timeZone).time(loadedAt))."
	}

	private var levelFooter: String {
		let rule = "The examples are for a day with poops at \(Self.exampleTimes). Your symptoms are never shared."
		guard friends.account.profile?.isSharingPaused == true else { return rule }
		return "Sharing is paused, so \(friend.name) sees \u{201C}Not sharing\u{201D} for now. " + rule
	}

	private static let exampleTimes = ShareLevel.times.example()
		.split(separator: ": ", maxSplits: 1).last!.replacing(", ", with: " and ")

	private func asking(_ wanted: Question) -> Binding<Bool> {
		Binding { question == wanted } set: { if !$0, question == wanted { question = nil } }
	}

	private func levelRow(_ level: ShareLevel) -> some View {
		Button { set(level) } label: {
			HStack(spacing: 12) {
				VStack(alignment: .leading, spacing: 3) {
					Text(level.title).font(.cardTitle).foregroundStyle(level == friend.myLevel ? .action : .cocoa)
					Text("\(friend.name) sees: \u{201C}\(level.example())\u{201D}")
					if let note = level.note { Text(note) }
				}
				.font(.supporting)
				.foregroundStyle(.mutedText)
				.multilineTextAlignment(.leading)
				.frame(maxWidth: .infinity, alignment: .leading)
				if friends.levelChanges[friend.id] == level {
					ProgressView()
				} else if friend.myLevel == level {
					Image(systemName: "checkmark.circle.fill").font(.system(size: 26, weight: .bold)).foregroundStyle(.action)
				}
			}
		}
		.buttonStyle(.row)
		.background(friend.myLevel == level ? .actionSoft : .clear)
		.disabled(friends.levelChanges[friend.id] != nil)
		.accessibilityElement(children: .combine)
		.accessibilityAddTraits(friend.myLevel == level ? .isSelected : [])
	}

	private func set(_ level: ShareLevel) {
		if level == friend.myLevel { return }
		Task {
			do {
				try await friends.setLevel(level, for: friend)
			} catch {
				let actual = friends.friend(friend.id)?.myLevel ?? friend.myLevel
				errorText = "The change was not confirmed. \(friend.name) may still see this level: \(actual.title). Try again when you have a connection."
			}
		}
	}

	private func leave(_ failure: String, _ change: @escaping () async throws -> Void) {
		isBusy = true
		Task {
			defer { isBusy = false }
			do {
				try await change()
			} catch ServerError.noConnection {
				errorText = failure + " There is no connection. Try again later."
			} catch {
				errorText = failure + " Try again later."
			}
		}
	}
}

private struct TheirPoops: View {
	let friend: Friend
	let words: FriendWords

	@Environment(\.dynamicTypeSize) private var textSize

	var body: some View {
		let layout = textSize.isAccessibilitySize
			? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
			: AnyLayout(HStackLayout(spacing: 14))
		VStack(alignment: .leading, spacing: 10) {
			layout {
				FriendFace(friend: friend)
				VStack(alignment: .leading, spacing: 2) {
					Text(title).font(.cardTitle)
					if let last = words.lastTime(of: friend.sharing) {
						Text(last).font(.supporting).foregroundStyle(.mutedText)
					}
				}
			}
			.accessibilityElement(children: .combine)
			ForEach(Array(detailed.enumerated()), id: \.offset) { _, poop in
				layout {
					StoolShapeArt(shape: poop.details.shape, size: poop.details.size, color: poop.details.color)
						.frame(width: 54)
					VStack(alignment: .leading, spacing: 2) {
						Text(words.time(poop.date)).font(.cardTitle)
						Text(poop.details.words).font(.supporting).foregroundStyle(.mutedText)
					}
				}
				.accessibilityElement(children: .combine)
			}
		}
	}

	/// The rows below show the times, unless one poop came without details.
	private var title: String {
		if case .times(let poops, _) = friend.sharing, !poops.isEmpty, poops.count == detailed.count { return words.count(of: poops) }
		return words.summary(of: friend.sharing)
	}

	private var detailed: [(date: Date, details: Poop)] {
		guard case .times(let poops, _) = friend.sharing else { return [] }
		return poops.compactMap { poop in poop.details.map { (poop.date, $0) } }
	}
}
