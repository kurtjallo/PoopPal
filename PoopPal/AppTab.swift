enum AppTab: CaseIterable, Identifiable {
	case home, tracker, friends, settings

	var id: Self { self }

	/// Friends are for adults.
	static func shown(for group: AgeGroup) -> [AppTab] {
		group == .adult ? allCases : allCases.filter { $0 != .friends }
	}

	var title: String {
		switch self {
		case .home: "Home"
		case .tracker: "Tracker"
		case .friends: "Friends"
		case .settings: "Settings"
		}
	}
}
