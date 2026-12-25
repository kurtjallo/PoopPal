import Foundation
import Testing
@testable import PoopPal

struct FriendWordsTests {
	private let newYork = TimeZone(identifier: "America/New_York")!
	private let poop = Poop(shape: .smoothSnake, size: .medium, color: .brown)

	/// New York time.
	private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = newYork
		return calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
	}

	private func words(now: Date, loadedAt: Date? = nil, in timeZone: TimeZone? = nil) -> FriendWords {
		FriendWords(now: now, loadedAt: loadedAt ?? now, timeZone: timeZone ?? newYork, locale: Locale(identifier: "en_US"))
	}

	/// Some versions of iOS put a special space before AM and PM.
	private func plain(_ text: String?) -> String? { text?.replacing("\u{202F}", with: " ") }

	private func summary(_ sharing: Friend.Sharing, now: Date? = nil, loadedAt: Date? = nil, in timeZone: TimeZone? = nil) -> String? {
		plain(words(now: now ?? at(24, 15), loadedAt: loadedAt, in: timeZone).summary(of: sharing))
	}

	@Test func `every state of a friend`() {
		#expect(summary(.nothing) == "Not sharing")
		#expect(summary(.yesNo(poopedToday: true)) == "Pooped today")
		#expect(summary(.yesNo(poopedToday: false)) == "Nothing logged yet")
		#expect(summary(.times([], last: nil)) == "Nothing logged yet")
		#expect(summary(.times([], last: at(23, 9))) == "Nothing logged yet")
		#expect(summary(.times([SharedPoop(date: at(24, 8, 10))], last: at(24, 8, 10))) == "1 time: 8:10 AM")
		let two = [SharedPoop(date: at(24, 8, 10)), SharedPoop(date: at(24, 13, 45), details: poop)]
		#expect(summary(.times(two, last: at(24, 13, 45))) == "2 times: 8:10 AM, 1:45 PM")
	}

	@Test func `a card shows the count and the times apart`() {
		let words = words(now: at(24, 15))
		let two = Friend.Sharing.times([SharedPoop(date: at(24, 8, 10)), SharedPoop(date: at(24, 13, 45))], last: nil)
		#expect(words.countAndTimes(of: two)?.count == "2×")
		#expect(words.count(of: [SharedPoop(date: at(24, 9))]) == "1 time")
		#expect(plain(words.countAndTimes(of: two)?.times) == "8:10 AM, 1:45 PM")
		#expect(words.countAndTimes(of: .times([], last: at(23, 9))) == nil)
		#expect(words.countAndTimes(of: .yesNo(poopedToday: true)) == nil)
		#expect(words.countAndTimes(of: .nothing) == nil)
	}

	@Test func `the last time shows only when there is nothing today`() {
		let words = words(now: at(24, 15))
		#expect(plain(words.lastTime(of: .times([], last: at(23, 21)))) == "Last time: yesterday at 9:00 PM")
		#expect(plain(words.lastTime(of: .times([], last: at(20, 7, 5)))) == "Last time: Dec 20 at 7:05 AM")
		// Midnight already passed where the friend is.
		#expect(plain(words.lastTime(of: .times([], last: at(24, 8)))) == "Last time: today at 8:00 AM")
		#expect(words.lastTime(of: .times([], last: nil)) == nil)
		#expect(words.lastTime(of: .times([SharedPoop(date: at(24, 8))], last: at(24, 8))) == nil)
		#expect(words.lastTime(of: .nothing) == nil)
		#expect(words.lastTime(of: .yesNo(poopedToday: false)) == nil)
	}

	@Test func `times use this phone's time zone, and name the day if it is not today here`() throws {
		let today = Friend.Sharing.times([SharedPoop(date: at(24, 8, 10))], last: at(24, 8, 10))
		#expect(summary(today, in: TimeZone(identifier: "America/Los_Angeles")) == "1 time: 5:10 AM")
		// 8:10 AM in Tokyo on December 25 is still the evening of December 24 in New York.
		let tokyo = Friend.Sharing.times([SharedPoop(date: at(24, 18, 10))], last: nil)
		#expect(summary(tokyo, now: at(25, 0, 30)) == "1 time: yesterday at 6:10 PM")
	}

	@Test func `an answer from yesterday does not say today`() {
		func old(_ sharing: Friend.Sharing) -> String? { summary(sharing, now: at(25, 0, 1), loadedAt: at(24, 23, 59)) }
		#expect(old(.yesNo(poopedToday: true)) == "Pooped before the last update")
		#expect(old(.yesNo(poopedToday: false)) == "Nothing logged at the last update")
		#expect(old(.times([], last: nil)) == "Nothing logged at the last update")
		#expect(old(.times([SharedPoop(date: at(24, 8, 10))], last: nil)) == "1 time: yesterday at 8:10 AM")
		#expect(old(.nothing) == "Not sharing")
	}

	@Test func `each level has an example of what the friend sees`() {
		let examples = ShareLevel.allCases.map { plain($0.example(locale: Locale(identifier: "en_US"))) }
		#expect(examples == ["Not sharing", "Pooped today", "2 times: 8:10 AM, 1:45 PM", "2 times: 8:10 AM, 1:45 PM"])
		#expect(ShareLevel.allCases == ShareLevel.allCases.sorted())
	}

	// MARK: The server's answer

	private func decode(_ fields: String) throws -> Friend.Sharing {
		let id = "00000000-0000-4000-8000-000000000001"
		let decoder = JSONDecoder()
		decoder.dateDecodingStrategy = .iso8601
		let row = #"{"friend_id":"\#(id)","display_name":"Bo","my_level":"yes_no",\#(fields)}"#
		let friend = try decoder.decode(FriendRow.self, from: Data(row.utf8)).friend
		#expect(friend.name == "Bo" && friend.myLevel == .yesNo)
		return friend.sharing
	}

	@Test func `each kind of answer from the server`() throws {
		#expect(try decode(#""pooped_today":null,"last_pooped_at":null,"poops_today":null"#) == .nothing)
		#expect(try decode(#""pooped_today":true,"last_pooped_at":null,"poops_today":null"#) == .yesNo(poopedToday: true))
		#expect(try decode(#""pooped_today":false,"last_pooped_at":null,"poops_today":[]"#) == .times([], last: nil))
		let date = at(24, 8, 10)
		let time = #""pooped_today":true,"last_pooped_at":"2026-12-24T13:10:00Z","poops_today":[{"at":"2026-12-24T13:10:00Z""#
		#expect(try decode(time + "}]") == .times([SharedPoop(date: date)], last: date))
		#expect(try decode(time + #","shape":4,"size":"medium","color":"brown"}]"#) == .times([SharedPoop(date: date, details: poop)], last: date))
		// A newer version of the app can add a color. The time still shows.
		#expect(try decode(time + #","shape":4,"size":"medium","color":"purple"}]"#) == .times([SharedPoop(date: date)], last: date))
	}
}
