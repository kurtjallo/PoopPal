import Foundation
import Observation

/// Your friends, and what you share with each of them. All of it stays in memory.
///
/// An answer can get lost after the server finished a change. So after a failure, this asks the server again.
/// If that fails too, it assumes that friends can see more, never less.
@Observable final class Friends {
	struct BlockedPerson: Identifiable, Equatable {
		let id: UUID
		/// Nil if you blocked them on another phone.
		let name: String?
	}

	let account: Account
	let links: InviteLinks
	/// Why the last refresh failed. Nil if it worked.
	private(set) var refreshError: ServerError?
	/// Levels that the server has not confirmed yet, by friend.
	private(set) var levelChanges: [UUID: ShareLevel] = [:]

	private let server: any FriendServer
	private let names: BlockedNames
	/// In memory until the server confirms the block, so a failed one leaves no name on the phone.
	private var blocking: [UUID: String] = [:]
	private var loaded: Loaded?
	/// Goes up with every refresh and change, so an older answer cannot replace a newer one.
	private var latestCall = 0
	private var accepting: (code: String, before: Set<UUID>)?

	private struct Loaded {
		let owner: UUID
		var friends: [Friend]
		let date: Date
	}

	init(account: Account, server: any FriendServer, links: InviteLinks, names: BlockedNames = BlockedNames()) {
		self.account = account
		self.server = server
		self.links = links
		self.names = names
	}

	/// The signed-in person. Nil while signed out.
	var owner: UUID? { account.phase == .signedIn ? account.store.owner : nil }

	/// Nil until the first answer for this account.
	var list: [Friend]? { current?.friends }
	var loadedAt: Date? { current?.date }

	/// Checks the owner on every read, so nobody sees the friends of the person before them.
	private var current: Loaded? { loaded?.owner == owner ? loaded : nil }

	func friend(_ id: UUID) -> Friend? { list?.first { $0.id == id } }

	/// Call this at the start, and each time someone signs in or out.
	func accountChanged() async {
		if owner == nil {
			loaded = nil
			accepting = nil
			blocking = [:]
			refreshError = nil
		}
		// The log keeps its owner after a sign-out, and so do the names.
		names.keepOnly(account.store.owner)
		await refresh()
	}

	func refresh() async {
		// Its own task, so a pull to refresh that SwiftUI cancels early still finishes.
		await Task { _ = try? await load() }.value
	}

	private func load() async throws -> [Friend] {
		guard let owner else { throw ServerError.signedOut }
		latestCall += 1
		let call = latestCall
		do {
			let friends = try await server.friends(of: owner)
			if call == latestCall, owner == self.owner {
				loaded = Loaded(owner: owner, friends: friends, date: .now)
				refreshError = nil
			}
			return friends
		} catch {
			guard let error = error as? ServerError else { throw error }
			if call == latestCall, owner == self.owner { refreshError = error }
			// Lets the account find out whether the login ended.
			if error == .signedOut { account.sync() }
			throw error
		}
	}
}

// MARK: Changes

extension Friends {
	/// Shows the new level only after the server confirmed it.
	func setLevel(_ level: ShareLevel, for friend: Friend) async throws {
		guard levelChanges[friend.id] == nil else { return }
		levelChanges[friend.id] = level
		defer { levelChanges[friend.id] = nil }
		do {
			try await change { try await server.setLevel(level, for: friend.id, owner: $0) }
			update(friend.id) { $0.myLevel = level }
		} catch {
			guard let friends = try? await load() else {
				update(friend.id) { $0.myLevel = max(friend.myLevel, level) }
				throw error
			}
			if friends.first(where: { $0.id == friend.id })?.myLevel != level { throw error }
		}
	}

	func remove(_ friend: Friend) async throws {
		do {
			try await change { try await server.removeFriend(friend.id, owner: $0) }
			update(friend.id, nil)
		} catch {
			guard let friends = try? await load(), !friends.contains(where: { $0.id == friend.id }) else { throw error }
		}
	}

	func block(_ friend: Friend) async throws {
		guard let owner else { throw ServerError.signedOut }
		blocking[friend.id] = friend.name
		do {
			try await change { try await server.block(friend.id, owner: $0) }
			names.save(names.names(for: owner).merging([friend.id: friend.name]) { $1 }, for: owner)
			update(friend.id, nil)
		} catch {
			// A missing friend is not enough proof here, because they could have removed you.
			guard let blocked = try? await blockedPeople(), blocked.contains(where: { $0.id == friend.id }) else { throw error }
			update(friend.id, nil)
		}
	}

	func report(_ friend: Friend, reason: String) async throws {
		guard let owner else { throw ServerError.signedOut }
		try await server.report(friend.id, reason: reason, owner: owner)
	}

	func blockedPeople() async throws -> [BlockedPerson] {
		guard let owner else { throw ServerError.signedOut }
		let blocked = try await server.blockedPeople(of: owner)
		let known = names.names(for: owner).merging(blocking) { $1 }.filter { blocked.contains($0.key) }
		if owner == self.owner { names.save(known, for: owner) }
		return blocked
			.map { BlockedPerson(id: $0, name: known[$0]) }
			.sorted { ($0.name ?? "\u{10FFFF}", $0.id.uuidString) < ($1.name ?? "\u{10FFFF}", $1.id.uuidString) }
	}

	func unblock(_ person: BlockedPerson) async throws {
		guard let owner else { throw ServerError.signedOut }
		try await server.unblock(person.id, owner: owner)
	}

	/// Drops the answer of any refresh that overlaps with the change.
	private func change(_ call: (UUID) async throws -> Void) async throws {
		guard let owner else { throw ServerError.signedOut }
		latestCall += 1
		defer { latestCall += 1 }
		try await call(owner)
		guard owner == self.owner else { throw ServerError.signedOut }
	}

	/// Without an edit, the friend leaves the list.
	private func update(_ id: UUID, _ edit: ((inout Friend) -> Void)?) {
		guard current != nil, let index = loaded?.friends.firstIndex(where: { $0.id == id }) else { return }
		if let edit {
			edit(&loaded!.friends[index])
		} else {
			loaded!.friends.remove(at: index)
		}
	}
}

// MARK: Invites

extension Friends {
	func createInvite() async throws -> URL {
		guard let owner else { throw ServerError.signedOut }
		guard let link = links.link(for: try await server.createInvite(owner: owner)) else { throw ServerError.unavailable }
		return link
	}

	/// Call this only after the person agreed. Returns the new friend, or nil if you were friends already.
	func accept(code: String) async throws -> Friend? {
		guard let owner else { throw ServerError.signedOut }
		if accepting?.code != code {
			accepting = (code, Set(try await load().map(\.id)))
		}
		let before = accepting?.before ?? []
		do {
			try await server.acceptInvite(code, owner: owner)
		} catch {
			// The server accepts a code once. If the answer got lost, a second try fails, but the friend is there.
			guard let added = try? await load().first(where: { !before.contains($0.id) }) else { throw error }
			accepting = nil
			return added
		}
		accepting = nil
		return try? await load().first { !before.contains($0.id) }
	}
}
