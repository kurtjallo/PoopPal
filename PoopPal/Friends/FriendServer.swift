import Foundation
import Supabase

/// Everything that friends and sharing need from the server.
/// Every call fails with `.signedOut` if someone other than `owner` is signed in.
protocol FriendServer {
	func friends(of owner: UUID) async throws -> [Friend]
	func setLevel(_ level: ShareLevel, for friend: UUID, owner: UUID) async throws
	func removeFriend(_ friend: UUID, owner: UUID) async throws
	func block(_ person: UUID, owner: UUID) async throws
	func unblock(_ person: UUID, owner: UUID) async throws
	/// IDs only. The server does not tell the names.
	func blockedPeople(of owner: UUID) async throws -> [UUID]
	/// `.refused` means too many reports today.
	func report(_ person: UUID, reason: String, owner: UUID) async throws

	/// Returns the code. `.refused` means too many open invites.
	func createInvite(owner: UUID) async throws -> String
	/// `.refused` means that the code does not work. The server does not say why.
	func acceptInvite(_ code: String, owner: UUID) async throws
}

extension SupabaseServer: FriendServer {
	func friends(of owner: UUID) async throws -> [Friend] {
		try await signedIn(as: owner) {
			let rows: [FriendRow] = try await client.rpc("friends_today").execute().value
			return rows.map(\.friend)
		}
	}

	func setLevel(_ level: ShareLevel, for friend: UUID, owner: UUID) async throws {
		nonisolated struct Row: Decodable { let level: ShareLevel }
		try await signedIn(as: owner) {
			let rows: [Row] = try await client.from("friend_links").update(["level": level])
				.eq("owner_id", value: owner).eq("viewer_id", value: friend).select("level").execute().value
			// The answer proves the change. No row means that this friend is gone.
			guard rows.first?.level == level else { throw ServerError.refused }
		}
	}

	func removeFriend(_ friend: UUID, owner: UUID) async throws {
		try await signedIn(as: owner) { try await client.rpc("remove_friend", params: ["other": friend]).execute() }
	}

	func block(_ person: UUID, owner: UUID) async throws {
		try await signedIn(as: owner) { try await client.rpc("block_user", params: ["other": person]).execute() }
	}

	func unblock(_ person: UUID, owner: UUID) async throws {
		try await signedIn(as: owner) {
			try await client.from("blocks").delete(returning: .minimal)
				.eq("blocker_id", value: owner).eq("blocked_id", value: person).execute()
		}
	}

	func blockedPeople(of owner: UUID) async throws -> [UUID] {
		nonisolated struct Row: Decodable { let blocked_id: UUID }
		return try await signedIn(as: owner) {
			let rows: [Row] = try await client.from("blocks")
				.select("blocked_id").eq("blocker_id", value: owner).execute().value
			return rows.map(\.blocked_id)
		}
	}

	func report(_ person: UUID, reason: String, owner: UUID) async throws {
		try await signedIn(as: owner) {
			try await client.rpc("report_user", params: ["other": person.uuidString, "reason": reason]).execute()
		}
	}

	func createInvite(owner: UUID) async throws -> String {
		try await signedIn(as: owner) { try await client.rpc("create_invite").execute().value }
	}

	func acceptInvite(_ code: String, owner: UUID) async throws {
		try await signedIn(as: owner) { try await client.rpc("accept_invite", params: ["code": code]).execute() }
	}
}

/// A row of `friends_today()`.
nonisolated struct FriendRow: Decodable {
	struct PoopRow: Decodable {
		let at: Date
		let shape: Int?
		let size: String?
		let color: String?
	}

	let friend_id: UUID
	let display_name: String
	let my_level: ShareLevel
	let pooped_today: Bool?
	let last_pooped_at: Date?
	let poops_today: [PoopRow]?

	var friend: Friend {
		Friend(id: friend_id, name: display_name, myLevel: my_level, sharing: sharing)
	}

	private var sharing: Friend.Sharing {
		guard let pooped_today else { return .nothing }
		guard let poops_today else { return .yesNo(poopedToday: pooped_today) }
		return .times(poops_today.map { SharedPoop(date: $0.at, details: $0.details) }, last: last_pooped_at)
	}
}

private nonisolated extension FriendRow.PoopRow {
	var details: Poop? {
		guard
			let shape = shape.flatMap(StoolShape.init),
			let size = size.flatMap(StoolSize.init),
			let color = color.flatMap(StoolColor.init)
		else { return nil }
		return Poop(shape: shape, size: size, color: color)
	}
}
