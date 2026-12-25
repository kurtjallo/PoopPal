import Foundation
import Observation
import UIKit
import UserNotifications

enum PhonePermission {
	case notAsked, allowed, denied
}

/// What the app needs from iOS to receive notifications.
protocol PhoneNotifications {
	func permission() async -> PhonePermission
	/// iOS shows its question only once. Later calls return the earlier answer.
	func askPermission() async -> PhonePermission
	/// Asks Apple for this phone's token.
	func connect()
	/// Stops every notification for this app, also without a connection.
	func disconnect()
}

struct SystemNotifications: PhoneNotifications {
	func permission() async -> PhonePermission {
		switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
		case .notDetermined: .notAsked
		case .denied: .denied
		default: .allowed
		}
	}

	func askPermission() async -> PhonePermission {
		_ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
		return await permission()
	}

	func connect() { UIApplication.shared.registerForRemoteNotifications() }
	func disconnect() { UIApplication.shared.unregisterForRemoteNotifications() }
}

/// Apple runs two push services, and a token works in only one of them.
/// The signature decides which one, not the Debug or Release setting.
nonisolated enum PushService {
	static var isSandbox: Bool {
		#if targetEnvironment(simulator)
		true
		#else
		isSandbox(profile: Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision").flatMap { try? Data(contentsOf: $0) })
		#endif
	}

	/// The profile is a signed file with a readable property list inside.
	/// The App Store removes it, so an app without a profile uses the production service.
	static func isSandbox(profile: Data?) -> Bool {
		guard
			let profile,
			let start = profile.range(of: Data("<?xml".utf8)),
			let end = profile.range(of: Data("</plist>".utf8), in: start.lowerBound..<profile.endIndex),
			let list = try? PropertyListSerialization.propertyList(from: profile[start.lowerBound..<end.upperBound], format: nil),
			let entitlements = (list as? [String: Any])?["Entitlements"] as? [String: Any]
		else { return false }
		return entitlements["aps-environment"] as? String == "development"
	}
}

/// iOS reports tokens and taps here, sometimes before the first screen exists.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
	let inbox = PushInbox()

	func application(
		_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
	) -> Bool {
		UNUserNotificationCenter.current().delegate = self
		return true
	}

	func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
		inbox.onToken?(token.map { String(format: "%02x", $0) }.joined())
	}

	func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
		inbox.onFailure?()
	}

	// iOS does not promise that it calls these two on the main thread, but UIKit needs the answer there.
	nonisolated func userNotificationCenter(
		_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
		withCompletionHandler finish: @escaping () -> Void
	) {
		nonisolated(unsafe) let finish = finish
		DispatchQueue.main.async {
			self.inbox.taps += 1
			finish()
		}
	}

	nonisolated func userNotificationCenter(
		_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
		withCompletionHandler present: @escaping (UNNotificationPresentationOptions) -> Void
	) {
		nonisolated(unsafe) let present = present
		DispatchQueue.main.async {
			self.inbox.arrivals += 1
			present([.banner, .list])
		}
	}
}

@Observable final class PushInbox {
	fileprivate(set) var taps = 0
	/// Notifications that came in while the app was open.
	fileprivate(set) var arrivals = 0
	@ObservationIgnored var onToken: ((String) -> Void)?
	@ObservationIgnored var onFailure: (() -> Void)?
}
