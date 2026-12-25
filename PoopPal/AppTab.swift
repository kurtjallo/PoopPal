enum AppTab: String, CaseIterable, Identifiable {
	case today, history, patterns, settings

	var id: Self { self }

	var title: String {
		switch self {
		case .today: "Today"
		case .history: "History"
		case .patterns: "Patterns"
		case .settings: "Settings"
		}
	}

	var symbol: String {
		switch self {
		case .today: "sun.max"
		case .history: "calendar"
		case .patterns: "chart.bar"
		case .settings: "gearshape"
		}
	}
}
