import SwiftUI

/// Every text in the app uses one of these.
/// Titles and big numbers use Baloo 2, the typeface of the logo. A letter that it lacks comes from a system font.
extension Font {
	/// The name of a tab, on its color.
	static let largeHeader = baloo(40, .largeTitle)
	/// A question, or the title of a page.
	static let screenTitle = baloo(32, .title)
	/// A title inside a page.
	static let heading = baloo(24, .title3)

	static let button = Font.system(.title3, design: .rounded, weight: .black)
	static let cardTitle = Font.system(.title3, design: .rounded, weight: .heavy)
	/// Whole sentences.
	static let reading = Font.system(.body, design: .rounded, weight: .semibold)
	static let supporting = Font.system(.subheadline, design: .rounded, weight: .semibold)

	/// Only for the button of Google, which asks for this typeface. The file has only the letters of that button.
	static let googleName = "GoogleSans-Medium"
	static let balooName = "Baloo2-ExtraBold"

	static func baloo(_ size: CGFloat, _ style: TextStyle) -> Font {
		.custom(balooName, size: size, relativeTo: style)
	}
}
