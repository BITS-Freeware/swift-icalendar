import XCTest
@testable import ICALendar

final class ContentLineTests: XCTestCase {
    // MARK: Unfolding

    func testUnfoldSingleLine() {
        XCTAssertEqual(Unfold.unfold("BEGIN:VCALENDAR"), ["BEGIN:VCALENDAR"])
    }

    func testUnfoldCRLF() {
        XCTAssertEqual(
            Unfold.unfold("BEGIN:VCALENDAR\r\nVERSION:2.0\r\nEND:VCALENDAR"),
            ["BEGIN:VCALENDAR", "VERSION:2.0", "END:VCALENDAR"]
        )
    }

    func testUnfoldLFAndCR() {
        XCTAssertEqual(Unfold.unfold("A\nB\rC"), ["A", "B", "C"])
    }

    func testUnfoldContinuationSpace() {
        // The CRLF and the single fold space are removed; lines join directly.
        XCTAssertEqual(Unfold.unfold("DESCRIPTION:one\r\n two three"), ["DESCRIPTION:onetwo three"])
    }

    func testUnfoldContinuationTab() {
        XCTAssertEqual(Unfold.unfold("DESCRIPTION:one\r\n\ttwo"), ["DESCRIPTION:onetwo"])
    }

    func testUnfoldMultipleContinuations() {
        XCTAssertEqual(
            Unfold.unfold("DESCRIPTION:a\r\n b\r\n  c"),
            ["DESCRIPTION:ab c"]
        )
    }

    func testUnfoldLeadingSpaceOnFirstLineIsKept() {
        // A space at the start of the very first line is not a continuation.
        XCTAssertEqual(Unfold.unfold(" DESCRIPTION:x"), [" DESCRIPTION:x"])
    }

    func testUnfoldEmptyInput() {
        XCTAssertEqual(Unfold.unfold(""), [])
    }

    func testUnfoldTrailingNewline() {
        XCTAssertEqual(Unfold.unfold("A\r\n"), ["A"])
    }

    // MARK: Folding

    func testFoldShortLineUnchanged() {
        XCTAssertEqual(Fold.fold("BEGIN:VCALENDAR"), "BEGIN:VCALENDAR")
    }

    func testFoldExactly75OctetsUnchanged() {
        let line = String(repeating: "a", count: 75)
        XCTAssertEqual(Fold.fold(line), line)
    }

    func testFold76Octets() {
        let line = String(repeating: "a", count: 76)
        let folded = Fold.fold(line)
        let physical = folded.components(separatedBy: "\r\n")
        XCTAssertEqual(physical.count, 2)
        XCTAssertEqual(physical[0], String(repeating: "a", count: 75))
        XCTAssertEqual(physical[1], " a")
        // Round-trip.
        XCTAssertEqual(Unfold.unfold(folded), [line])
    }

    func testFoldLongLine() {
        let line = String(repeating: "b", count: 200)
        let folded = Fold.fold(line)
        let physical = folded.components(separatedBy: "\r\n")
        for p in physical {
            XCTAssertLessThanOrEqual(p.utf8.count, 75)
        }
        XCTAssertEqual(Unfold.unfold(folded), [line])
    }

    func testFoldNeverSplitsMultibyteCharacter() {
        // 30 emoji: 4 octets each = 120 octets; must fold without splitting.
        let line = String(repeating: "\u{1F600}", count: 30)
        let folded = Fold.fold(line)
        let physical = folded.components(separatedBy: "\r\n")
        for p in physical {
            XCTAssertLessThanOrEqual(p.utf8.count, 75)
        }
        XCTAssertEqual(Unfold.unfold(folded), [line])
    }

    func testFoldRoundTripMixedContent() {
        let line = "DESCRIPTION:" + String(repeating: "x", count: 100) + " \u{00E9}\u{1F600}"
        let folded = Fold.fold(line)
        XCTAssertEqual(Unfold.unfold(folded), [line])
    }
}
