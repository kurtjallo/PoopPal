import Foundation
import Observation

protocol PushServer {
	func registerPushToken(_ token: String, isSandbox: Bool, owner: UUID) async throws
	func removePushToken(_ token: String, owner: UUID) async throws
}

extension SupabaseServer: PushServer {
	func registerPushToken(_ token: String, isSandbox: Bool, owner: UUID) async throws {
		nonisolated struct Call: Encodable { let device_token: String, is_sandbox: Bool }
		try await signedIn(as: owner) {
			try await client.rpc("register_push_token", params: Call(device_token: token, is_sandbox: isSandbox)).execute()
		}
	}

	func removePushToken(_ token: String, owner: UUID) async throws {
		try await signedIn(as: owner) {
			try await client.rpc("remove_push_token", params: ["device_token": token]).execute()
		}
	}
}

/// Decides whether this phone gets notifications, and keeps its token on the server in step.
///
/// The choice belongs to one account, so the next person on this phone starts without notifications.
/// Turning off also disconnects the phone from Apple's push service, so it works without a connection.
@Observable final class Notifications {
	private struct Saved: Codable {
		let owner: UUID
		var isOn: Bool
		/// Set before each upload, because the answer can get lost. Nil after the server removed it.
		var token: String?
	}

	private static let key = "notifications"

	private(set) var permission = PhonePermission.notAsked
	private(set) var isChanging = false
	/// The app tries again when you open it.
	private(set) var registrationFailed = false

	private let account: Account
	private let server: any PushServer
	private let phone: any PhoneNotifications
	private let isSandbox: Bool
	private let defaults: UserDefaults
	private var saved: Saved? {
		didSet { defaults.set(try? JSONEncoder().encode(saved), forKey: Self.key) }
	}
	private var registration: Task<Void, Never>?
	/// The token that the server confirmed since the app started.
	private var confirmed: String?

	init(
		account: Account, server: any PushServer, phone: any PhoneNotifications,
		isSandbox: Bool, defaults: UserDefaults = .standard
	) {
		self.account = account
		self.server = server
		self.phone = phone
		self.isSandbox = isSandbox
		self.defaults = defaults
		saved = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }
		account.beforeSignOut = { [weak self] in await self?.disconnect($0) }
	}

	private var owner: UUID? { account.phase == .signedIn ? account.store.owner : nil }

	/// Nil until this person answered.
	private var choice: Bool? { saved?.owner == owner ? saved?.isOn : nil }

	var isOn: Bool { choice == true && permission == .allowed }
	var isUnanswered: Bool { owner != nil && choice == nil }
	/// The person wants notifications, but the iPhone settings do not allow them.
	var isBlockedByPhone: Bool { choice == true && permission == .denied }

	/// Call this when the app opens, and when someone signs in or out.
	func refresh() async {
		// The question from iOS makes the app active again, in the middle of `turnOn()`.
		if isChanging { return }
		permission = await phone.permission()
		if let saved, saved.owner != account.store.owner { self.saved = nil }
		if isOn {
			// The phone answers with its token, also when nothing changed.
			phone.connect()
		} else {
			await disconnect(owner)
		}
	}

	/// Call this only after the app explained what a notification says.
	func turnOn() async {
		guard let owner, !isChanging else { return }
		isChanging = true
		defer { isChanging = false }
		permission = await phone.askPermission()
		guard owner == self.owner else { return }
		saved = Saved(owner: owner, isOn: true, token: saved?.owner == owner ? saved?.token : nil)
		if permission == .allowed { phone.connect() }
	}

	func turnOff() async {
		guard let owner, !isChanging else { return }
		isChanging = true
		defer { isChanging = false }
		saved = Saved(owner: owner, isOn: false, token: saved?.owner == owner ? saved?.token : nil)
		await disconnect(owner)
	}

	/// The phone calls this after each `connect()`, and when Apple changes the token.
	func received(token: String) {
		registration?.cancel()
		registration = Task { [previous = registration] in
			await previous?.value
			await register(token)
		}
	}

	func registrationDidFail() {
		if isOn { registrationFailed = true }
	}

	/// For tests.
	func waitForRegistration() async { await registration?.value }

	private func register(_ token: String) async {
		guard !Task.isCancelled, isOn, let owner, confirmed != token else { return }
		let old = saved?.token
		saved?.token = token
		do {
			if let old, old != token { try? await server.removePushToken(old, owner: owner) }
			try Task.checkCancellation()
			try await server.registerPushToken(token, isSandbox: isSandbox, owner: owner)
			confirmed = token
			registrationFailed = false
		} catch is CancellationError {
		} catch {
			registrationFailed = true
		}
	}

	/// If the server cannot be reached, the token stays saved, and the next refresh tries again.
	private func disconnect(_ owner: UUID?) async {
		phone.disconnect()
		confirmed = nil
		registrationFailed = false
		// A registration that finishes later would put the token back.
		registration?.cancel()
		await registration?.value
		guard let owner, let saved, saved.owner == owner, let token = saved.token else { return }
		let removal = Task { try await server.removePushToken(token, owner: owner) }
		// A slow connection must not hold up a sign-out.
		let limit = Task {
			try await Task.sleep(for: .seconds(5))
			removal.cancel()
		}
		defer { limit.cancel() }
		do {
			try await removal.value
			if self.saved?.token == token { self.saved?.token = nil }
		} catch {}
	}
}
