import Foundation
import Testing
@testable import PoopPal

extension FakeServer: PushServer {
	func registerPushToken(_ token: String, isSandbox: Bool, owner: UUID) async throws {
		try check(owner)
		pushCalls.append("register \(token)")
		pushTokens[token] = owner
		if losesAnswers { throw ServerError.noConnection }
	}

	func removePushToken(_ token: String, owner: UUID) async throws {
		try check(owner)
		pushCalls.append("remove \(token)")
		if pushTokens[token] == owner { pushTokens[token] = nil }
	}
}

private final class FakePhone: PhoneNotifications {
	var status = PhonePermission.notAsked
	var answer = PhonePermission.allowed
	var questions = 0
	var isConnected = false

	func permission() async -> PhonePermission { status }
	func askPermission() async -> PhonePermission {
		if status == .notAsked {
			questions += 1
			status = answer
		}
		return status
	}
	func connect() { isConnected = true }
	func disconnect() { isConnected = false }
}

struct NotificationsTests {
	private let server = FakeServer()
	private let phone = FakePhone()
	private let defaults = UserDefaults(suiteName: UUID().uuidString)!

	/// The same phone after a restart keeps its defaults and its account.
	private func start(_ account: Account) -> Notifications {
		Notifications(account: account, server: server, phone: phone, isSandbox: true, defaults: defaults)
	}

	private func signIn(_ account: Account, as name: String) async throws -> UUID {
		try await account.signIn(with: .apple(TokenLogin(idToken: name, nonce: "n", name: name)))
		if case .replaceLog = account.question { try account.answerReplaceLog() }
		if case .name = account.question { try await account.answerName(name) }
		await account.waitForSync()
		return try #require(account.store.owner)
	}

	private func alex() async throws -> (account: Account, notifications: Notifications, id: UUID) {
		let account = Account(store: try .inMemory(), server: server)
		let notifications = start(account)
		let id = try await signIn(account, as: "Alex")
		await notifications.refresh()
		return (account, notifications, id)
	}

	private func receive(_ token: String, _ notifications: Notifications) async {
		notifications.received(token: token)
		await notifications.waitForRegistration()
	}

	@Test func `nothing is asked or sent before the person agrees`() async throws {
		let (_, notifications, _) = try await alex()
		await receive("a1", notifications)
		#expect(notifications.isUnanswered && !notifications.isOn)
		#expect(phone.questions == 0 && !phone.isConnected && server.pushCalls.isEmpty)
	}

	@Test func `turning on asks iOS and registers the token once`() async throws {
		let (_, notifications, id) = try await alex()
		await notifications.turnOn()
		#expect(notifications.isOn && phone.isConnected && phone.questions == 1)
		await receive("a1", notifications)
		await receive("a1", notifications)
		#expect(server.pushTokens == ["a1": id])
		#expect(server.pushCalls == ["register a1"])
	}

	@Test func `a new token replaces the old one, also after a restart`() async throws {
		let (account, notifications, id) = try await alex()
		await notifications.turnOn()
		await receive("a1", notifications)
		let restarted = start(account)
		await restarted.refresh()
		#expect(restarted.isOn && phone.isConnected)
		await receive("a2", restarted)
		#expect(server.pushTokens == ["a2": id])
	}

	@Test func `a failed registration is tried again`() async throws {
		let (_, notifications, id) = try await alex()
		await notifications.turnOn()
		server.failure = .noConnection
		await receive("a1", notifications)
		#expect(notifications.registrationFailed && notifications.isOn)
		server.failure = nil
		await receive("a1", notifications)
		#expect(!notifications.registrationFailed)
		#expect(server.pushTokens == ["a1": id])
	}

	@Test func `not now is remembered`() async throws {
		let (account, notifications, _) = try await alex()
		await notifications.turnOff()
		#expect(!notifications.isUnanswered && phone.questions == 0)
		#expect(!start(account).isUnanswered)
	}

	@Test func `saying no to iOS is not on, and starts after a change in the iPhone settings`() async throws {
		let (_, notifications, _) = try await alex()
		phone.answer = .denied
		await notifications.turnOn()
		#expect(!notifications.isOn && notifications.isBlockedByPhone && !phone.isConnected)
		phone.status = .allowed
		await notifications.refresh()
		#expect(notifications.isOn && phone.isConnected)
	}

	@Test func `switching off removes the token, in the app or in the iPhone settings`() async throws {
		let (_, notifications, _) = try await alex()
		await notifications.turnOn()
		await receive("a1", notifications)
		await notifications.turnOff()
		#expect(server.pushTokens.isEmpty && !phone.isConnected && !notifications.isOn)

		await notifications.turnOn()
		await receive("a1", notifications)
		phone.status = .denied
		await notifications.refresh()
		#expect(server.pushTokens.isEmpty && !phone.isConnected)
	}

	@Test func `switching off without a connection stops the phone now and the server later`() async throws {
		let (_, notifications, id) = try await alex()
		await notifications.turnOn()
		await receive("a1", notifications)
		server.failure = .noConnection
		await notifications.turnOff()
		#expect(!phone.isConnected && !notifications.isOn)
		#expect(server.pushTokens == ["a1": id])
		server.failure = nil
		await notifications.refresh()
		#expect(server.pushTokens.isEmpty)
	}

	@Test func `a registration without an answer is still removed later`() async throws {
		let (_, notifications, _) = try await alex()
		await notifications.turnOn()
		server.losesAnswers = true
		await receive("a1", notifications)
		#expect(server.pushTokens.count == 1)
		await notifications.turnOff()
		#expect(server.pushTokens.isEmpty)
	}

	@Test(arguments: [true, false])
	func `signing out removes the token before the login goes away`(erasingLog: Bool) async throws {
		let (account, notifications, _) = try await alex()
		await notifications.turnOn()
		// Not registered yet. The sign-out must win.
		notifications.received(token: "a1")
		try await account.signOut(erasingLog: erasingLog)
		#expect(server.pushTokens.isEmpty && !phone.isConnected && server.signedInUser == nil)
		await receive("a1", notifications)
		#expect(server.pushTokens.isEmpty)
	}

	@Test func `signing out without a connection still stops the phone`() async throws {
		let (account, notifications, _) = try await alex()
		await notifications.turnOn()
		await receive("a1", notifications)
		server.failure = .noConnection
		try await account.signOut(erasingLog: false)
		#expect(account.phase == .signedOut && !phone.isConnected)
	}

	@Test func `the next person on this phone starts without notifications`() async throws {
		let (account, notifications, _) = try await alex()
		await notifications.turnOn()
		await receive("a1", notifications)
		server.failure = .noConnection
		try await account.signOut(erasingLog: true)
		await notifications.refresh()
		server.failure = nil

		let bo = try await signIn(account, as: "Bo")
		await notifications.refresh()
		await receive("a1", notifications)
		#expect(notifications.isUnanswered && !notifications.isOn && !phone.isConnected)
		#expect(server.pushTokens["a1"] != bo)
		await notifications.turnOn()
		await receive("a1", notifications)
		#expect(server.pushTokens == ["a1": bo])
		#expect(phone.questions == 1)
	}

	@Test func `the same person gets notifications again after signing in`() async throws {
		let (account, notifications, id) = try await alex()
		await notifications.turnOn()
		await receive("a1", notifications)
		try await account.signOut(erasingLog: false)
		await notifications.refresh()
		#expect(!notifications.isOn)
		_ = try await signIn(account, as: "Alex")
		await notifications.refresh()
		await receive("a1", notifications)
		#expect(notifications.isOn && server.pushTokens == ["a1": id])
	}

	@Test func `the signature decides which push service the token is for`() {
		func profile(_ entitlements: String) -> Data {
			var data = Data([0x30, 0x82, 0xFF, 0x00])
			data += Data(#"<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>Entitlements</key><dict>\#(entitlements)</dict></dict></plist>"#.utf8)
			return data + Data([0xA0, 0x00, 0xFE])
		}
		#expect(PushService.isSandbox(profile: profile("<key>aps-environment</key><string>development</string>")))
		#expect(!PushService.isSandbox(profile: profile("<key>aps-environment</key><string>production</string>")))
		#expect(!PushService.isSandbox(profile: profile("")))
		#expect(!PushService.isSandbox(profile: nil))
		#expect(!PushService.isSandbox(profile: Data("junk <?xml".utf8)))
	}
}
