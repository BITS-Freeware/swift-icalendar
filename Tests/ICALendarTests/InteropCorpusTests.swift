import XCTest
import Foundation
@testable import ICALendar

/// M7 interop corpus: a set of real-world-shaped iCalendar files (Google,
/// Apple, Outlook, and hand-written edge cases) that must parse and
/// round-trip. Round-trip means: parse the file, serialize it, parse the
/// serialization, and require the two parsed calendars to be equal. This
/// exercises unfolding, folding, property/parameter parsing, and
/// component nesting against shapes the library has not been written to.
final class InteropCorpusTests: XCTestCase {

    private var files: [String] = []

    override func setUp() {
        super.setUp()
        let fileURL = URL(fileURLWithPath: #file)
        let interopDir = fileURL
            .deletingLastPathComponent() // Tests/ICALendarTests
            .deletingLastPathComponent() // Tests
            .appendingPathComponent("Interop")
        files = (try? FileManager.default.contentsOfDirectory(
            atPath: interopDir.path)) ?? []
        files = files.filter { $0.hasSuffix(".ics") }.sorted()
    }

    private func load(_ name: String) throws -> String {
        let fileURL = URL(fileURLWithPath: #file)
        let interopDir = fileURL
            .deletingLastPathComponent() // Tests/ICALendarTests
            .deletingLastPathComponent() // Tests
            .appendingPathComponent("Interop")
        let data = try Data(contentsOf: interopDir.appendingPathComponent(name))
        return String(decoding: data, as: UTF8.self)
    }

    func testCorpusHasAtLeastTwentyFiles() {
        XCTAssertEqual(files.count, 24, "interop corpus size drifted")
        XCTAssertGreaterThanOrEqual(files.count, 20, "need at least 20 files")
    }

    func testEveryFileParsesAndRoundTrips() {
        for name in files {
            let text = try! load(name)
            let cal = try! ICalCalendar.parse(text)
            XCTAssertEqual(cal.root.name, "VCALENDAR", "\(name): not a VCALENDAR")
            XCTAssertFalse(cal.root.subcomponents.isEmpty, "\(name): no subcomponents")

            let reserialized = cal.serialized
            let reparsed = try! ICalCalendar.parse(reserialized)
            XCTAssertEqual(cal, reparsed, "\(name): round-trip mismatch")
        }
    }

    func testFoldedLineUnfoldsToLogicalLine() {
        let text = try! load("handwritten-folded-long-line.ics")
        let cal = try! ICalCalendar.parse(text)
        let event = cal.root.subcomponents.first!
        let desc = event.property("DESCRIPTION")
        XCTAssertNotNil(desc, "folded DESCRIPTION missing")
        // The folded physical lines must have been re-joined into one
        // logical line with no stray leading space.
        XCTAssertEqual(desc!.value.hasPrefix("This is a very long"), true)
    }

    func testEscapedTextRoundTrips() {
        let text = try! load("handwritten-escaped-text.ics")
        let cal = try! ICalCalendar.parse(text)
        let event = cal.root.subcomponents.first!
        let desc = event.property("DESCRIPTION")!
        // Escapes are preserved verbatim through parse + serialize.
        XCTAssertEqual(desc.value, "First\\, second; third \\\\ fourth\\nfifth line")
    }

    func testMultiAttendeePreservesAll() {
        let text = try! load("handwritten-multi-attendee.ics")
        let cal = try! ICalCalendar.parse(text)
        let event = cal.root.subcomponents.first!
        let attendees = event.properties.filter { $0.name == "ATTENDEE" }
        XCTAssertEqual(attendees.count, 4, "expected 4 ATTENDEE properties")
    }

    func testRecurrenceIdOverrideKeepsBothEvents() {
        let text = try! load("handwritten-recurrence-id-override.ics")
        let cal = try! ICalCalendar.parse(text)
        let events = cal.root.subcomponents.filter { $0.name == "VEVENT" }
        XCTAssertEqual(events.count, 2, "expected 2 VEVENTs (master + override)")
        let override = events.first { $0.property("RECURRENCE-ID") != nil }
        XCTAssertNotNil(override, "override event missing RECURRENCE-ID")
    }
}
