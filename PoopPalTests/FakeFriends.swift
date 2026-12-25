import Foundation
@testable import PoopPal

extension FakeServer: FriendServer {
	func addPerson(_ name: String) -> UUID {
		let id = UUID()
		people[id] = Person(profile: Profile(name: name, timeZone: "UTC"))
		return id
	}

	func befriend(_ a: UUID, _ b: UUID) {
		levels[a, default: [:]][b] = levels[a]?[b] ?? .times
		levels[b, default: [:]][a] = levels[b]?[a] ?? .times
	}

	func friends(of owner: UUID) async throws -> [Friend] {
		try check(owner)
		if let readFailure { throw readFailure }
		let answer = (levels[owner] ?? [:]).map { id, level in
			let isHidden = people[id]!.profile!.isSharingPaused || levels[id]![owner] == .off
			return Friend(
				id: id, name: people[id]!.profile!.name, myLevel: level,
				sharing: isHidden ? .nothing : times[id] ?? .times([], last: nil)
			)
		}
		try await beforeFriendsArrive?()
		return answer.sorted { $0.name < $1.name }
	}

	func setLevel(_ level: ShareLevel, for friend: UUID, owner: UUID) async throws {
		try check(owner)
		guard levels[owner]?[friend] != nil else { throw ServerError.refused }
		levels[owner]![friend] = level
		if losesAnswers { throw ServerError.noConnection }
	}

	func removeFriend(_ friend: UUID, owner: UUID) async throws {
		try check(owner)
		levels[owner]?[friend] = nil
		levels[friend]?[owner] = nil
		if losesAnswers { throw ServerError.noConnection }
	}

	func block(_ person: UUID, owner: UUID) async throws {
		try check(owner)
		blocks[owner, default: []].insert(person)
		try await removeFriend(person, owner: owner)
	}

	func unblock(_ person: UUID, owner: UUID) async throws {
		try check(owner)
		blocks[owner]?.remove(person)
	}

	func blockedPeople(of owner: UUID) async throws -> [UUID] {
		try check(owner)
		if let readFailure { throw readFailure }
		return Array(blocks[owner] ?? [])
	}

	func report(_ person: UUID, reason: String, owner: UUID) async throws {
		try check(owner)
		if reports.count >= 10 { throw ServerError.refused }
		reports.append((person, reason))
	}

	func createInvite(owner: UUID) async throws -> String {
		try check(owner)
		if invites.values.filter({ $0 == owner }).count >= 10 { throw ServerError.refused }
		let code = UUID().uuidString.lowercased().replacing("-", with: "")
		invites[code] = owner
		return code
	}

	func acceptInvite(_ code: String, owner: UUID) async throws {
		try check(owner)
		guard
			let inviter = invites[code], inviter != owner,
			blocks[inviter]?.contains(owner) != true, blocks[owner]?.contains(inviter) != true
		else { throw ServerError.refused }
		invites[code] = nil
		acceptedCodes.append(code)
		befriend(owner, inviter)
		if losesAnswers { throw ServerError.noConnection }
	}
}
