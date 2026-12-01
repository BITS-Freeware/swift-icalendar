import XCTest
@testable import ICALendar

/// Tests for `RecurrenceSet`: RDATE, EXDATE, and RECURRENCE-ID layered on top
/// of the RRULE expansion engine (RFC 5545 3.8.5.1–3.8.5.3).
final class RecurrenceSetTests: XCTestCase {

    // MARK: - Helpers

    /// Builds a `ResolvedZone` for a Foundation identifier, or nil.
    private func zone(_ tz: String?) -> ResolvedZone? {
        guard let tz else { return nil }
        let f = TimeZone(identifier: tz)!
        return ResolvedZone(identifier: tz) { f.secondsFromGMT(for: $0) }
    }

    /// Formats an occurrence's local wall clock as `yyyy-MM-dd HH:mm`.
    private func fmt(_ o: Occurrence) -> String {
        String(format: "%04d-%02d-%02d %02d:%02d",
               o.local.date.year, o.local.date.month, o.local.date.day,
               o.local.time.hour, o.local.time.minute)
    }

    /// The first `n` occurrences of a set as local `yyyy-MM-dd HH:mm` strings.
    private func first(_ set: RecurrenceSet, _ n: Int) -> [String] {
        var out: [String] = []
        for o in set.occurrences {
            out.append(fmt(o))
            if out.count == n { break }
        }
        return out
    }

    /// All occurrences of a set as local `yyyy-MM-dd HH:mm` strings (bounded).
    private func all(_ set: RecurrenceSet, _ cap: Int = 200) -> [String] {
        var out: [String] = []
        for o in set.occurrences {
            out.append(fmt(o))
            if out.count == cap { break }
        }
        return out
    }

    // MARK: - RDATE

    func testRdateAddsInstances() {
        // Weekly on Mondays from 1997-09-01, plus two RDATEs (a Tuesday and a
        // Wednesday) that are not in the RRULE expansion.
        let set = RecurrenceSet(
            dtstart: ICalDateTime.parse("19970901T090000")!,
            rule: Recur.parse("FREQ=WEEKLY;COUNT=5")!,
            zone: zone("America/New_York"),
            rdates: [ICalDateTime.parse("19970902T090000")!,
                     ICalDateTime.parse("19970903T090000")!])
        // Mondays: Sep 1, 8, 15, 22, 29. RDATEs: Sep 2, 3.
        XCTAssertEqual(first(set, 7),
                       ["1997-09-01 09:00","1997-09-02 09:00","1997-09-03 09:00",
                        "1997-09-08 09:00","1997-09-15 09:00","1997-09-22 09:00",
                        "1997-09-29 09:00"])
    }

    func testRdateCoincidentWithRuleEmittedOnce() {
        // An RDATE that matches an RRULE occurrence must appear once.
        let set = RecurrenceSet(
            dtstart: ICalDateTime.parse("19970901T090000")!,
            rule: Recur.parse("FREQ=WEEKLY;COUNT=3")!,
            zone: zone("America/New_York"),
            rdates: [ICalDateTime.parse("19970908T090000")!])
        XCTAssertEqual(first(set, 3),
                       ["1997-09-01 09:00","1997-09-08 09:00","1997-09-15 09:00"])
    }

    // MARK: - EXDATE

    func testExdateRemovesInstances() {
        // Daily from 1997-09-01, COUNT=5, with Sep 3 and Sep 5 excluded.
        let set = RecurrenceSet(
            dtstart: ICalDateTime.parse("19970901T090000")!,
            rule: Recur.parse("FREQ=DAILY;COUNT=5")!,
            zone: zone("America/New_York"),
            exdates: [ICalDateTime.parse("19970903T090000")!,
                      ICalDateTime.parse("19970905T090000")!])
        // Daily: Sep 1,2,3,4,5. EXDATE removes 3 and 5.
        XCTAssertEqual(first(set, 3),
                       ["1997-09-01 09:00","1997-09-02 09:00","1997-09-04 09:00"])
    }

    func testExdateDoesNotCountTowardCount() {
        // EXDATE removes instances but does not extend the rule: COUNT=3 still
        // yields at most 3 base occurrences, minus the excluded one.
        let set = RecurrenceSet(
            dtstart: ICalDateTime.parse("19970901T090000")!,
            rule: Recur.parse("FREQ=DAILY;COUNT=3")!,
            zone: zone("America/New_York"),
            exdates: [ICalDateTime.parse("19970902T090000")!])
        // Daily: Sep 1,2,3. EXDATE removes 2.
        XCTAssertEqual(first(set, 3),
                       ["1997-09-01 09:00","1997-09-03 09:00"])
    }

    // MARK: - RECURRENCE-ID

    func testRecurrenceIdMovesInstance() {
        // Daily from 1997-09-01, COUNT=4. Override the Sep 3 instance to Sep 4
        // 10:00 (a new time). The Sep 3 instance is removed; Sep 4 10:00 added.
        let set = RecurrenceSet(
            dtstart: ICalDateTime.parse("19970901T090000")!,
            rule: Recur.parse("FREQ=DAILY;COUNT=4")!,
            zone: zone("America/New_York"),
            overrides: [RecurrenceOverride(
                id: ICalDateTime.parse("19970903T090000")!,
                dtstart: ICalDateTime.parse("19970904T100000")!)])
        // Base: Sep 1 09:00, Sep 2 09:00, Sep 3 09:00 (removed), Sep 4 09:00.
        // Override adds Sep 4 10:00.
        XCTAssertEqual(first(set, 4),
                       ["1997-09-01 09:00","1997-09-02 09:00","1997-09-04 09:00",
                        "1997-09-04 10:00"])
    }

    func testRecurrenceIdNoRule() {
        // A single instance (no rule) moved by an override.
        let set = RecurrenceSet(
            dtstart: ICalDateTime.parse("19970901T090000")!,
            rule: nil,
            zone: zone("America/New_York"),
            overrides: [RecurrenceOverride(
                id: ICalDateTime.parse("19970901T090000")!,
                dtstart: ICalDateTime.parse("19970901T150000")!)])
        XCTAssertEqual(first(set, 1), ["1997-09-01 15:00"])
    }

    // MARK: - Combined

    func testCombinedRdateExdateOverride() {
        // Daily from 1997-09-01, COUNT=5 (Sep 1-5).
        // RDATE adds Sep 6. EXDATE removes Sep 2. Override moves Sep 4 to
        // Sep 4 11:00.
        let set = RecurrenceSet(
            dtstart: ICalDateTime.parse("19970901T090000")!,
            rule: Recur.parse("FREQ=DAILY;COUNT=5")!,
            zone: zone("America/New_York"),
            rdates: [ICalDateTime.parse("19970906T090000")!],
            exdates: [ICalDateTime.parse("19970902T090000")!],
            overrides: [RecurrenceOverride(
                id: ICalDateTime.parse("19970904T090000")!,
                dtstart: ICalDateTime.parse("19970904T110000")!)])
        // Base: 1,2,3,4,5. EXDATE removes 2. Override removes 4 09:00, adds
        // 4 11:00. RDATE adds 6.
        // Result: 1 09:00, 3 09:00, 4 11:00, 5 09:00, 6 09:00.
        XCTAssertEqual(first(set, 5),
                       ["1997-09-01 09:00","1997-09-03 09:00","1997-09-04 11:00",
                        "1997-09-05 09:00","1997-09-06 09:00"])
    }

    // MARK: - No rule, no overrides

    func testNoRuleNoOverrides() {
        // A single instance: just the base DTSTART.
        let set = RecurrenceSet(
            dtstart: ICalDateTime.parse("19970901T090000")!,
            rule: nil,
            zone: zone("America/New_York"))
        XCTAssertEqual(first(set, 1), ["1997-09-01 09:00"])
    }

    // MARK: - Range query

    func testRangeQuery() {
        // Daily from 1997-09-01, COUNT=5. Query Sep 3-4.
        let set = RecurrenceSet(
            dtstart: ICalDateTime.parse("19970901T090000")!,
            rule: Recur.parse("FREQ=DAILY;COUNT=5")!,
            zone: zone("America/New_York"))
        let got = set.occurrences(
            from: ICalDateTime.parse("19970903T000000")!,
            through: ICalDateTime.parse("19970904T235959")!)
        XCTAssertEqual(got.map { fmt($0) },
                       ["1997-09-03 09:00","1997-09-04 09:00"])
    }

    // MARK: - UTC normalization

    func testUtcRdateNormalizedToZone() {
        // A UTC RDATE converted to the zone's local wall clock.
        // 1997-09-02T14:00:00Z = 1997-09-02 10:00 EDT (UTC-4).
        let set = RecurrenceSet(
            dtstart: ICalDateTime.parse("19970901T090000")!,
            rule: Recur.parse("FREQ=WEEKLY;COUNT=1")!,
            zone: zone("America/New_York"),
            rdates: [ICalDateTime.parse("19970902T140000Z")!])
        XCTAssertEqual(first(set, 2),
                       ["1997-09-01 09:00","1997-09-02 10:00"])
    }
}
