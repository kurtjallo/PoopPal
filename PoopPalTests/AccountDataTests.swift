import CoreTransferable
import CryptoKit
import Foundation
import Supabase
import Testing
@testable import PoopPal

struct LogExportTests {
	@Test func `the file has one line for each log, with the day where you were`() throws {
		let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
		let date = Date(timeIntervalSince1970: 1_798_761_600) // 2027-01-01 00:00 UTC
		let red = Poop(shape: .liquid, size: .large, color: .red, colorCause: .food)
		let entries = [
			LogEntry(kind: .poop(red), occurredAt: date, timeZone: tokyo, symptoms: [.visibleBlood, .straining], isOnPeriod: true),
			LogEntry(kind: .checkIn, occurredAt: date - 60, timeZone: .gmt),
		]
		let newYork = try #require(TimeZone(identifier: "America/New_York"))
		let lines = LogExport(entries: entries, timeZone: newYork).csv.components(separatedBy: "\r\n")
		#expect(lines == [
			"Day,Time (America/New_York),Time (UTC),Kind,Shape type (1-7),Shape,Size,Color,Color cause,Symptoms,On period",
			"2027-01-01,2026-12-31 19:00:00,2027-01-01 00:00:00,poop,7,liquid,large,red,food,straining; visible blood,yes",
			"2026-12-31,2026-12-31 18:59:00,2026-12-31 23:59:00,check-in,,,,,,,",
			"",
		])
	}

	@Test func `the share sheet gets a CSV file`() async throws {
		let export = LogExport(entries: [LogEntry(kind: .checkIn, occurredAt: .now)])
		let provider = NSItemProvider()
		provider.register(export)
		#expect(provider.registeredTypeIdentifiers == ["public.comma-separated-values-text"])
		let data = try await withCheckedThrowingContinuation { continuation in
			_ = provider.loadDataRepresentation(for: .commaSeparatedText) { data, error in
				continuation.resume(with: data.map(Result.success) ?? .failure(error ?? CocoaError(.fileReadUnknown)))
			}
		}
		#expect(String(decoding: data, as: UTF8.self) == export.csv)
	}

	@Test func `no cell needs quotes or can start a formula`() {
		let entries = StoolShape.allCases.flatMap { shape in
			StoolColor.allCases.map { color in
				LogEntry(
					kind: .poop(Poop(shape: shape, size: .small, color: color, colorCause: .medicine)),
					occurredAt: .now,
					symptoms: Set(Symptom.allCases)
				)
			}
		}
		let lines = LogExport(entries: entries).csv.split(separator: "\r\n")
		#expect(lines.count == entries.count + 1)
		for line in lines {
			let cells = line.split(separator: ",", omittingEmptySubsequences: false)
			#expect(cells.count == 11)
			#expect(cells.allSatisfy { !$0.contains("\"") && !"=+-@\t".contains($0.first ?? " ") })
		}
	}
}

struct AccountDataTests {
	@Test(arguments: [
		("  Alex ", "Alex"), ("A\u{7}l\nex", "Alex"), ("", nil), (" \n ", nil),
		(String(repeating: "a", count: 30), String(repeating: "a", count: 30)),
		("\u{202E}xelA", "xelA"), ("Al\u{2028}ex\u{2066}", "Alex"), ("\u{200B}", nil), ("\u{200D}\u{3164} \u{2800}", nil),
		("علی\u{200C}رضا", "علی\u{200C}رضا"), ("👨‍👩‍👧 Zoë", "👨‍👩‍👧 Zoë"),
		(String(repeating: "a", count: 31), nil), (String(repeating: "👨‍👩‍👧", count: 10), nil),
	] as [(String, String?)])
	func `names follow the server's rules`(text: String, expected: String?) {
		#expect(DisplayName.clean(text) == expected)
	}

	@Test func `Apple gets the hash of a new random value each time`() {
		let nonce = Nonce()
		#expect(nonce.value.count == 64)
		#expect(nonce.value != Nonce().value)
		#expect(nonce.hash == SHA256.hash(data: Data(nonce.value.utf8)).map { String(format: "%02x", $0) }.joined())
	}

	@Test func `a check-in sends its empty fields, so an edit clears the old values`() throws {
		let entry = LogEntry(kind: .checkIn, occurredAt: .now, symptoms: [.fever])
		let data = try JSONEncoder().encode(ServerEntry(entry, owner: UUID()))
		let fields = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
		for name in ["shape", "size", "color", "color_cause"] { #expect(fields[name] is NSNull, "\(name)") }
		#expect(Set(fields.keys) == Set(ServerEntry.columns.split(separator: ",").map(String.init)))
	}

	@Test func `a time does not drift, however often it goes to the server and back`() throws {
		let midnight = Date(timeIntervalSince1970: 1_798_761_600) // 2027-01-01 00:00 UTC
		#expect(ServerEntry.text(midnight - 0.000_01) == "2027-01-01T00:00:00.000Z")
		for millisecond in 0..<1000 {
			let sent = ServerEntry.text(midnight + Double(millisecond) / 1000)
			#expect(sent == String(format: "2027-01-01T00:00:00.%03dZ", millisecond))
			let returned = try Date(sent, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
			#expect(ServerEntry.text(returned) == sent)
		}
	}

	@Test func `a value from a newer app version is skipped and does not break the restore`() throws {
		func row(symptoms: String) throws -> ServerEntry {
			let json = """
				{"id":"\(UUID())","owner_id":"\(UUID())","kind":"check_in","occurred_at":0,
				"local_day":"2026-12-24","symptoms":["\(symptoms)"],"on_period":false}
				"""
			return try JSONDecoder().decode(ServerEntry.self, from: Data(json.utf8))
		}
		#expect(try row(symptoms: "fever").entry?.symptoms == [.fever])
		#expect(try row(symptoms: "hiccups").entry == nil)
	}

	@Test func `errors say whether to wait, sign in, or give up on one log`() {
		#expect(SupabaseServer.serverError(URLError(.notConnectedToInternet)) == .noConnection)
		#expect(SupabaseServer.serverError(AuthError.sessionMissing) == .signedOut)
		#expect(SupabaseServer.serverError(FunctionsError.httpError(code: 401, data: Data())) == .signedOut)
		#expect(SupabaseServer.serverError(FunctionsError.httpError(code: 502, data: Data())) == .unavailable)
		#expect(SupabaseServer.serverError(PostgrestError(code: "23514", message: "")) == .refused)
		#expect(SupabaseServer.serverError(PostgrestError(code: "42501", message: "")) == .unavailable)
		let name = #"new row for relation "profiles" violates check constraint "display_name_is_polite""#
		#expect(SupabaseServer.serverError(PostgrestError(code: "23514", message: name)) == .nameNotAllowed)
	}

	/// Nothing answers at this address, so `.noConnection` means that the app tried to send the request.
	@Test func `a call for an account that is not signed in is never sent`() async throws {
		let (me, other) = (UUID(), UUID())
		let url = try #require(URL(string: "http://127.0.0.1:9"))
		let server = SupabaseServer(url: url, key: "key", loginStorage: FixedLogin(user: me, token: "token"))
		let entry = LogEntry(kind: .checkIn, occurredAt: .now)
		await #expect(throws: ServerError.noConnection) { try await server.upload(entry, owner: me) }
		await #expect(throws: ServerError.signedOut) { try await server.upload(entry, owner: other) }
		await #expect(throws: ServerError.signedOut) { try await server.entries(of: other, after: nil) }
		await #expect(throws: ServerError.signedOut) { try await server.friends(of: other) }
		await #expect(throws: ServerError.signedOut) { try await server.deleteAccount(other, appleCode: nil) }
	}

	@Test func `answers from the server are not kept in a cache on disk`() {
		#expect(SupabaseServer.connection.urlCache?.diskCapacity ?? 0 == 0)
	}

	@Test func `a build without a server has no accounts`() {
		#expect(SupabaseServer([:]) == nil)
		#expect(SupabaseServer(["SupabaseURL": "", "SupabasePublishableKey": ""]) == nil)
		#expect(SupabaseServer(["SupabaseURL": "https:", "SupabasePublishableKey": "key"]) == nil)
		#expect(SupabaseServer(["SupabaseURL": "https://example.test", "SupabasePublishableKey": ""]) == nil)
		#expect(SupabaseServer(["SupabaseURL": "https://example.test", "SupabasePublishableKey": "key"]) != nil)
	}
}
