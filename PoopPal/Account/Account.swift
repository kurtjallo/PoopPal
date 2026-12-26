import Foundation
import Observation

/// The optional account, and the backup that comes with it. The log works the same without it.
///
/// A log belongs to one account from its first upload until you delete the log or that account.
/// Only that account can receive it. Signing out does not change this.
@Observable final class Account {
	enum Phase {
		case signedOut
		case signedIn
	}

	enum Backup: Equatable {
		case running
		case done(Date)
		case waitingForConnection
		/// It runs again when you open the app or log something.
		case failed
	}

	/// What must be answered before a sign-in can finish. Nothing is uploaded until then.
	enum SignInQuestion: Equatable {
		case name(suggestion: String)
		/// The log on this phone belongs to someone else's account.
		case replaceLog
		/// The log belongs to an account that someone asked to delete here, but the answer got lost.
		/// The app cannot know if this is the same person, so it must ask before it adds the log.
		case keepLog
	}

	let store: EntryStore
	private(set) var phase: Phase
	private(set) var backup = Backup.running
	private(set) var profile: Profile?
	private(set) var question: SignInQuestion?
	/// Set when the account was deleted somewhere else.
	private(set) var accountDisappeared = false

	/// False for someone who turned out to be under 18. The account can then only be deleted or signed out.
	/// The next sign-in sets it back.
	@ObservationIgnored var mayUpload = true

	/// Runs while the login still works. It must not take long.
	@ObservationIgnored var beforeSignOut: ((_ owner: UUID) async -> Void)?

	private let server: any AccountServer
	private let defaults: UserDefaults
	private var signingIn: SigningIn?
	private var isChangingAccount = false
	private var syncTask: Task<Void, Never>?
	private var needsSync = false
	private var needsDownload = false
	/// False if the last download had logs that this version of the app cannot read.
	private var couldReadWholeBackup = true
	/// The account that the person asked to delete, until the server shows that it still exists.
	/// The app can close before the answer comes, and the login of a deleted account ends after a while.
	/// Then nothing can prove the deletion, and the log must not stay locked to an account that is gone.
	private var deletionAsked: UUID? {
		get { defaults.string(forKey: "deletionAsked").flatMap(UUID.init) }
		set { defaults.set(newValue?.uuidString, forKey: "deletionAsked") }
	}
	/// The kind of the last finished sign-in on this phone. Another kind can lead to a second, empty account.
	private(set) var lastLogin: LoginKind? {
		didSet { defaults.set(lastLogin?.rawValue, forKey: "lastLogin") }
	}
	/// True from the start of a sign-in until it finished or was dropped. The app can close in between.
	/// The login that is left then must not be used, even if it belongs to the owner of the log:
	/// a code for a forgotten password signs you in before the new password is saved.
	private var hasUnfinishedSignIn: Bool {
		get { defaults.bool(forKey: "hasUnfinishedSignIn") }
		set { defaults.set(newValue, forKey: "hasUnfinishedSignIn") }
	}
	/// Goes up before and after each change of the pause switch.
	private var pauseChanges = 0
	private var nameChanges = 0

	private struct SigningIn {
		let user: UUID
		let login: LoginKind
		let suggestedName: String
		var profile: Profile?
		var mayReplaceLog = false
		var keepsLog = false
	}

	init(store: EntryStore, server: any AccountServer, defaults: UserDefaults = .standard) {
		self.store = store
		self.server = server
		self.defaults = defaults
		lastLogin = defaults.string(forKey: "lastLogin").flatMap(LoginKind.init)
		let isSignedIn = store.owner != nil && server.signedInUser == store.owner
		phase = isSignedIn && !defaults.bool(forKey: "hasUnfinishedSignIn") ? .signedIn : .signedOut
	}

	/// The log is linked to an account, but nobody is signed in.
	var isBackupPaused: Bool { phase == .signedOut && store.owner != nil }

	var isChangingPause: Bool { !pauseChanges.isMultiple(of: 2) }

	/// Changes that exist only on this phone.
	var waitingCount: Int { (try? store.pendingChanges().count) ?? 0 }

	/// Call this each time the app comes to the front.
	func appOpened() async {
		// iOS keeps a login when you delete the app, and a sign-in can stop halfway.
		// Such a login has no consent, so it must not be used.
		if phase == .signedOut, !isChangingAccount, signingIn == nil,
			let user = server.signedInUser, user != store.owner || hasUnfinishedSignIn {
			await server.signOut()
			// A new sign-in can start in the meantime.
			if !isChangingAccount, signingIn == nil { hasUnfinishedSignIn = false }
		}
		sync(downloading: true)
	}
}

// MARK: Sign in and out

extension Account {
	/// Call this only after the person agreed to the backup.
	/// Afterwards, either the phase is `.signedIn`, or `question` holds the next step.
	func signIn(with login: Login) async throws {
		guard phase == .signedOut, !isChangingAccount else { return }
		isChangingAccount = true
		defer { isChangingAccount = false }
		accountDisappeared = false
		hasUnfinishedSignIn = true
		do {
			let user = try await server.signIn(with: login)
			let profile = try await server.profile(of: user)
			signingIn = SigningIn(user: user, login: login.kind, suggestedName: login.suggestedName, profile: profile)
			try finishSignIn()
		} catch {
			await dropSignIn()
			throw error
		}
	}

	/// Sends a code by email. The code and the password then go to `signIn`.
	func signUp(email: String, password: String, robotToken: String) async throws {
		guard phase == .signedOut else { return }
		try await server.signUp(email: email, password: password, robotToken: robotToken)
	}

	func sendCode(to email: String, for purpose: CodePurpose, robotToken: String) async throws {
		guard phase == .signedOut else { return }
		try await server.sendCode(to: email, for: purpose, robotToken: robotToken)
	}

	/// Creates the profile. If this fails, the question stays, so the person can try again.
	func answerName(_ name: String) async throws {
		guard let user = signingIn?.user, !isChangingAccount else { return }
		isChangingAccount = true
		defer { isChangingAccount = false }
		let timeZone = TimeZone.current.identifier
		try await server.saveProfile(of: user, name: name, timeZone: timeZone)
		signingIn?.profile = Profile(name: name, timeZone: timeZone)
		try finishSignIn()
	}

	/// The person agreed to delete the log on this phone, which belongs to another account.
	func answerReplaceLog() throws {
		signingIn?.mayReplaceLog = true
		try finishSignIn()
	}

	/// The person said that the log is theirs. It joins the new account.
	func answerKeepLog() throws {
		guard question == .keepLog else { return }
		signingIn?.keepsLog = true
		try finishSignIn()
	}

	func cancelSignIn() async {
		guard signingIn != nil, !isChangingAccount else { return }
		// The next sign-in must not start before this one is gone.
		isChangingAccount = true
		defer { isChangingAccount = false }
		await dropSignIn()
	}

	private func dropSignIn() async {
		signingIn = nil
		question = nil
		await server.signOut()
		hasUnfinishedSignIn = false
	}

	/// Asks the next open question, or links the log to the account and starts the backup.
	private func finishSignIn() throws {
		guard let signingIn else { return }
		let isOther = store.owner != nil && store.owner != signingIn.user
		if isOther, !signingIn.mayReplaceLog, !signingIn.keepsLog, !store.entries.isEmpty || waitingCount > 0 {
			question = store.owner == deletionAsked ? .keepLog : .replaceLog
			return
		}
		guard let profile = signingIn.profile else {
			question = .name(suggestion: signingIn.suggestedName)
			return
		}
		if isOther { if signingIn.keepsLog { try store.unlink() } else { try store.eraseLog() } }
		try store.link(to: signingIn.user)
		self.profile = profile
		lastLogin = signingIn.login
		hasUnfinishedSignIn = false
		mayUpload = true
		self.signingIn = nil
		question = nil
		phase = .signedIn
		isChangingAccount = false
		sync(downloading: true)
	}

	/// The log stays linked to its account unless it is erased here.
	func signOut(erasingLog: Bool) async throws {
		guard phase == .signedIn, !isChangingAccount, let owner = store.owner else { return }
		isChangingAccount = true
		defer { isChangingAccount = false }
		await stopSync()
		if erasingLog { try store.eraseLog() }
		await beforeSignOut?(owner)
		await server.signOut()
		deletionAsked = nil
		phase = .signedOut
		profile = nil
	}
}

// MARK: Delete the account

extension Account {
	/// True if the app must also cancel an Apple login. If nobody knows, asking Apple is the safe choice.
	func usesApple() async -> Bool {
		let kinds = await server.loginKinds()
		return kinds.isEmpty || kinds.contains(.apple)
	}

	/// Gets the whole log first. The download waits for a connection that is gone for a moment, but the question
	/// about Apple fails at once, and then someone without an Apple login would be asked for one.
	func prepareDeletion() async -> (hasWholeLog: Bool, usesApple: Bool) {
		let hasWholeLog = await downloadWholeLog()
		return (hasWholeLog, await usesApple())
	}

	/// Returns false if Apple may still list the app, so the person must remove it in the phone's settings.
	/// The log on this phone stays. It is no longer linked, so it can join a new account later.
	func deleteAccount(appleCode: String?) async throws -> Bool {
		// An earlier try worked, but its answer got lost.
		if accountDisappeared { return false }
		guard phase == .signedIn, !isChangingAccount, let owner = store.owner else { throw ServerError.signedOut }
		isChangingAccount = true
		defer { isChangingAccount = false }
		await stopSync()
		deletionAsked = owner
		var appleRevoked = false
		do {
			appleRevoked = try await server.deleteAccount(owner, appleCode: appleCode)
		} catch {
			// The answer can get lost after the server finished. A missing profile proves that the account is gone.
			guard await isGone(owner) else {
				isChangingAccount = false
				sync()
				throw error
			}
		}
		await forgetAccount()
		return appleRevoked
	}

	private func isGone(_ owner: UUID) async -> Bool {
		do {
			return try await server.profile(of: owner) == nil
		} catch {
			return false
		}
	}

	private func forgetAccount() async {
		phase = .signedOut
		profile = nil
		do {
			try store.unlink()
			deletionAsked = nil
			lastLogin = nil
		} catch {
			// The login stays, so the next start finds the missing account and tries this again.
			return
		}
		await server.signOut()
	}
}

// MARK: Change the name

extension Account {
	/// The profile shows the new name only after the server saved it.
	func changeName(_ name: String) async throws {
		guard phase == .signedIn, !isChangingAccount, let owner = store.owner else { throw ServerError.signedOut }
		try await server.saveName(name, of: owner)
		nameChanges += 1
		if store.owner == owner { profile?.name = name }
	}
}

// MARK: Pause sharing

extension Account {
	/// The profile shows a pause only after the server confirmed it.
	/// If the answer gets lost and the server cannot be asked again, this assumes that friends can see your poops.
	func setSharingPaused(_ isPaused: Bool) async throws {
		guard phase == .signedIn, !isChangingAccount, let owner = store.owner else { throw ServerError.signedOut }
		if isChangingPause { return }
		pauseChanges += 1
		defer { pauseChanges += 1 }
		do {
			try await server.saveSharingPaused(isPaused, of: owner)
			if store.owner == owner { profile?.isSharingPaused = isPaused }
		} catch {
			let actual = try? await server.profile(of: owner)?.isSharingPaused
			if store.owner == owner { profile?.isSharingPaused = actual ?? false }
			if actual != isPaused { throw error }
		}
	}
}

// MARK: Backup

extension Account {
	/// Starts a backup, or adds another round to the one that is running. Never blocks logging.
	func sync(downloading: Bool = false) {
		guard phase == .signedIn, !isChangingAccount, let owner = store.owner else { return }
		needsSync = true
		needsDownload = needsDownload || downloading
		guard syncTask == nil else { return }
		syncTask = Task {
			await runSync(for: owner)
			syncTask = nil
			// Another account can sign in while this one still ends.
			if needsSync { sync() }
		}
	}

	/// Returns false if logs from another phone, or from a newer version of the app, may be missing here.
	func downloadWholeLog() async -> Bool {
		sync(downloading: true)
		await syncTask?.value
		return phase == .signedIn && !needsDownload && couldReadWholeBackup
	}

	/// Waits until nothing is running. For tests.
	func waitForSync() async {
		await syncTask?.value
	}

	/// Waits for the current step, so nothing of this account is still moving when the account changes.
	private func stopSync() async {
		syncTask?.cancel()
		await syncTask?.value
		needsSync = false
		needsDownload = false
	}

	private func runSync(for owner: UUID) async {
		let log = LogSync(owner: owner, store: store, server: server)
		backup = .running
		do {
			var refused = 0
			while needsSync {
				needsSync = false
				let (pauseChange, nameChange) = (pauseChanges, nameChanges)
				guard var current = try await server.profile(of: owner) else {
					accountDisappeared = true
					return await forgetAccount()
				}
				// This answer can be older than a change that finished in the meantime.
				if pauseChange != pauseChanges, let profile { current.isSharingPaused = profile.isSharingPaused }
				if nameChange != nameChanges, let profile { current.name = profile.name }
				profile = current
				deletionAsked = nil
				await updateTimeZone(of: owner)
				if mayUpload { refused = try await log.upload() }
				if needsDownload {
					couldReadWholeBackup = try await log.download()
					needsDownload = false
				}
			}
			backup = refused == 0 ? .done(.now) : .failed
		} catch ServerError.signedOut {
			phase = .signedOut
			profile = nil
		} catch ServerError.noConnection {
			backup = .waitingForConnection
		} catch {
			backup = .failed
		}
		needsSync = false
	}

	/// Decides what "today" means for friends. A failure must not stop the backup.
	private func updateTimeZone(of owner: UUID) async {
		let timeZone = TimeZone.current.identifier
		guard profile?.timeZone != timeZone else { return }
		do {
			try await server.saveTimeZone(timeZone, of: owner)
			profile?.timeZone = timeZone
		} catch {}
	}
}
