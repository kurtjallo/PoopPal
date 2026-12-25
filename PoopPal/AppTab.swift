import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
	case home, tracker, friends, settings

	var id: Self { self }

	var title: String {
		switch self {
		case .home: "Home"
		case .tracker: "Tracker"
		case .friends: "Friends"
		case .settings: "Settings"
		}
	}
}
