import SwiftUI

struct SharingSection: View {
	let account: Account
	let friends: Friends
	@State private var errorText: String?

	var body: some View {
		Section {
			if account.isChangingPause {
				LabeledContent("Pause sharing") { ProgressView() }
					.frame(minHeight: 31)
			} else if let profile = account.profile {
				Toggle("Pause sharing", isOn: Binding { profile.isSharingPaused } set: { pause($0) })
			} else {
				LabeledContent("Pause sharing", value: "Not checked yet")
			}
			NavigationLink("Blocked people") { BlockedPeopleView(friends: friends) }
		} header: {
			Text("Sharing")
		} footer: {
			Text(note)
		}
		.alert("The change was not confirmed", isPresented: Binding { errorText != nil } set: { if !$0 { errorText = nil } }) {
		} message: {
			Text(errorText ?? "")
		}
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
		List {
			if let people, !people.isEmpty {
				Section {
					ForEach(people) { person in
						Button { selected = person } label: {
							LabeledContent(name(person)) { Text("Unblock").foregroundStyle(.action) }
								.contentShape(.rect)
						}
						.buttonStyle(.plain)
						.accessibilityElement(children: .combine)
					}
				} footer: {
					Text("The names are saved only on the phone where you blocked someone.")
				}
			}
		}
		.overlay {
			if loadFailed, people == nil {
				ContentUnavailableView("Could not load the list", systemImage: "wifi.slash", description: Text("Pull down to try again."))
			} else if people == nil {
				ProgressView()
			} else if people?.isEmpty == true {
				ContentUnavailableView("Nobody is blocked", systemImage: "hand.raised")
			}
		}
		.navigationTitle("Blocked people")
		.navigationBarTitleDisplayMode(.inline)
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
