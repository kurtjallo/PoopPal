import SwiftUI

struct SharingSection: View {
	let account: Account
	@State private var errorText: String?

	var body: some View {
		CardGroup(note: note) {
			if account.isChangingPause {
				LabeledContent { ProgressView() } label: { label }.cardRow()
			} else if let profile = account.profile {
				Toggle(isOn: Binding { profile.isSharingPaused } set: { pause($0) }) { label }
					.tint(.actionFill)
					.cardRow()
			} else {
				LabeledContent { Text("Not checked yet").font(.supporting).foregroundStyle(.mutedText) } label: { label }.cardRow()
			}
			NavigationLink(value: SettingsView.Page.blocked) {
				TileLabel(title: "Blocked people", symbol: "hand.raised.fill", color: .tileOrange, opensPage: true)
			}
			.buttonStyle(.row)
		}
		.alert("The change was not confirmed", isPresented: Binding { errorText != nil } set: { if !$0 { errorText = nil } }) {
		} message: {
			Text(errorText ?? "")
		}
	}

	private var label: some View {
		TileLabel(title: "Pause sharing", symbol: "pause.fill", color: .tileTeal)
	}

	private var note: String {
		switch account.profile?.isSharingPaused {
		case true?: "Sharing is paused. All friends see \u{201C}Not sharing\u{201D}, and they are not told why."
		case false?: "Sharing is on. Each friend sees what you chose for them."
		case nil: "The app needs a connection to check whether sharing is paused."
		}
	}

	private func pause(_ isPaused: Bool) {
		Task {
			do {
				try await account.setSharingPaused(isPaused)
			} catch {
				errorText = account.profile?.isSharingPaused == true
					? "Sharing is still paused. Try again later."
					: "Friends may be able to see your poops. Try again when you have a connection."
			}
		}
	}
}

struct BlockedPeopleView: View {
	let friends: Friends
	@State private var people: [Friends.BlockedPerson]?
	@State private var selected: Friends.BlockedPerson?
	@State private var loadFailed = false
	@State private var unblockFailed = false

	var body: some View {
		CardPage {
			if let people, !people.isEmpty {
				CardGroup(note: people.contains { $0.name == nil } ? "The names are saved only on the phone where you blocked someone." : nil) {
					ForEach(people) { person in
						Button { selected = person } label: {
							HStack {
								Text(name(person)).frame(maxWidth: .infinity, alignment: .leading)
								Text("Unblock").foregroundStyle(.action)
							}
						}
						.buttonStyle(.row)
						.accessibilityElement(children: .combine)
					}
				}
			} else {
				Group {
					if loadFailed {
						ContentUnavailableView("Could not load the list", systemImage: "wifi.slash", description: Text("Pull down to try again."))
					} else if people == nil {
						ProgressView()
					} else {
						ContentUnavailableView("Nobody is blocked", systemImage: "hand.raised")
					}
				}
				.frame(maxWidth: .infinity, minHeight: 300)
			}
		}
		.pageBar("Blocked people", color: .blue)
		.task { await load() }
		.refreshable { await load() }
		.confirmationDialog(
			"Unblock \(selected.map(name) ?? "")?",
			isPresented: Binding { selected != nil } set: { if !$0 { selected = nil } },
			titleVisibility: .visible,
			presenting: selected
		) { person in
			Button("Unblock") { unblock(person) }
		} message: { _ in
			Text("You do not become friends again. One of you needs a new invite for that.")
		}
		.alert("Not unblocked", isPresented: $unblockFailed) {} message: {
			Text("Try again when you have a connection.")
		}
	}

	private func name(_ person: Friends.BlockedPerson) -> String { person.name ?? "Name not on this phone" }

	private func load() async {
		do {
			people = try await friends.blockedPeople()
			loadFailed = false
		} catch {
			loadFailed = true
		}
	}

	private func unblock(_ person: Friends.BlockedPerson) {
		Task {
			do {
				try await friends.unblock(person)
				people?.removeAll { $0.id == person.id }
			} catch {
				unblockFailed = true
			}
		}
	}
}
