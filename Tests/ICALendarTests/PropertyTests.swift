import XCTest
@testable import ICALendar

final class PropertyTests: XCTestCase {
    // MARK: Parsing

    func testParseSimple() {
        let p = PropertyParser.parse("VERSION:2.0")
        XCTAssertEqual(p?.name, "VERSION")
        XCTAssertEqual(p?.value, "2.0")
        XCTAssertTrue(p?.parameters.isEmpty == true)
    }

    func testParseBareParameter() {
        let p = PropertyParser.parse("ATTENDEE;ROLE=REQ-PARTICIPANT;RSVP:mailto:alice@example.com")
        XCTAssertEqual(p?.name, "ATTENDEE")
        XCTAssertEqual(p?.value, "mailto:alice@example.com")
        XCTAssertEqual(p?.parameters.count, 2)
        XCTAssertEqual(p?.parameters[0].name, "ROLE")
        XCTAssertEqual(p?.parameters[0].values, ["REQ-PARTICIPANT"])
        XCTAssertEqual(p?.parameters[1].name, "RSVP")
        XCTAssertTrue(p?.parameters[1].values.isEmpty == true)
    }

    func testParseQuotedParameter() {
        let p = PropertyParser.parse("X-TEST;NOTE=\"hello, world\":v")
        XCTAssertEqual(p?.parameters[0].name, "NOTE")
        XCTAssertEqual(p?.parameters[0].values, ["hello, world"])
        XCTAssertEqual(p?.value, "v")
    }

    func testParseMultiValuedParameter() {
        let p = PropertyParser.parse("X-TEST;MEMBER=a,b,c:v")
        XCTAssertEqual(p?.parameters[0].values, ["a", "b", "c"])
    }

    func testParseColonInsideQuotedParameter() {
        let p = PropertyParser.parse("X-TEST;NOTE=\"a:b\":v")
        XCTAssertEqual(p?.value, "v")
        XCTAssertEqual(p?.parameters[0].values, ["a:b"])
    }

    func testParseColonInValue() {
        let p = PropertyParser.parse("URL:http://example.com/x")
        XCTAssertEqual(p?.name, "URL")
        XCTAssertEqual(p?.value, "http://example.com/x")
    }

    func testParseNoColonReturnsNil() {
        XCTAssertNil(PropertyParser.parse("NOVALUECOLON"))
    }

    func testParseEmptyValue() {
        let p = PropertyParser.parse("SUMMARY:")
        XCTAssertEqual(p?.name, "SUMMARY")
        XCTAssertEqual(p?.value, "")
    }

    // MARK: Serialization

    func testSerializeSimple() {
        let p = ICalProperty(name: "VERSION", value: "2.0")
        XCTAssertEqual(p.serialized, "VERSION:2.0")
    }

    func testSerializeParameters() {
        let p = ICalProperty(
            name: "ATTENDEE",
            parameters: [
                .init(name: "ROLE", values: ["REQ-PARTICIPANT"]),
                .init(name: "RSVP", values: []),
            ],
            value: "mailto:alice@example.com"
        )
        XCTAssertEqual(
            p.serialized,
            "ATTENDEE;ROLE=REQ-PARTICIPANT;RSVP:mailto:alice@example.com"
        )
    }

    func testSerializeQuotesWhenNeeded() {
        let p = ICalProperty(name: "X", parameters: [.init(name: "NOTE", values: ["a,b"])], value: "v")
        XCTAssertEqual(p.serialized, "X;NOTE=\"a,b\":v")
    }

    func testSerializeUnquotedWhenSafe() {
        let p = ICalProperty(name: "X", parameters: [.init(name: "NOTE", values: ["plain"])], value: "v")
        XCTAssertEqual(p.serialized, "X;NOTE=plain:v")
    }

    func testRoundTrip() {
        let original = "ATTENDEE;ROLE=CHAIR;CN=\"Doe, Jane\":mailto:jane@example.com"
        let p = PropertyParser.parse(original)
        XCTAssertEqual(p?.serialized, original)
    }

    // MARK: TEXT escaping

    func testEscapeBackslash() {
        XCTAssertEqual(TextEscape.escape("a\\b"), "a\\\\b")
    }

    func testEscapeSemicolon() {
        XCTAssertEqual(TextEscape.escape("a;b"), "a\\;b")
    }

    func testEscapeComma() {
        XCTAssertEqual(TextEscape.escape("a,b"), "a\\,b")
    }

    func testEscapeNewline() {
        XCTAssertEqual(TextEscape.escape("a\nb"), "a\\nb")
        XCTAssertEqual(TextEscape.escape("a\rb"), "a\\nb")
    }

    func testEscapePlain() {
        XCTAssertEqual(TextEscape.escape("plain text"), "plain text")
    }

    func testUnescapeAll() {
        XCTAssertEqual(TextEscape.unescape("a\\\\b\\;c\\,d\\ne"), "a\\b;c,d\ne")
    }

    func testEscapeUnescapeRoundTrip() {
        let raw = "line1\nline2; with, comma\\ and backslash"
        XCTAssertEqual(TextEscape.unescape(TextEscape.escape(raw)), raw)
    }

    func testUnescapeUnknownEscapeKeptVerbatim() {
        XCTAssertEqual(TextEscape.unescape("a\\qb"), "a\\qb")
    }
}
