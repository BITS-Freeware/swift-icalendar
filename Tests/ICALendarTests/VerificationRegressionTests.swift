import XCTest
import Foundation
@testable import ICALendar

/// Regressions found while verifying the hostile-input hardening: inputs
/// that still trapped, valid rules whose results changed, and a VTIMEZONE
/// UNTIL compared in the wrong time scale.
final class VerificationRegressionTests: XCTestCase {
    private let start = ICalDateTime.parse("20240101T090000")!

    private func expand(_ rrule: String, _ n: Int = 3, from: String = "20240101T090000") -> [String] {
        let rule = Recur.parse(rrule)!
        let dtstart = ICalDateTime.parse(from)!
        return RecurrenceEngine(rule: rule, dtstart: dtstart).occurrences.prefix(n)
            .map { $0.local.description }
    }

    // MARK: Signed BY* values

    func testMinimumIntegerInSignedPartsDoesNotTrap() {
        let minInt = "-9223372036854775808"
        for part in ["BYMONTHDAY", "BYYEARDAY", "BYWEEKNO", "BYSETPOS"] {
            let rrule = "FREQ=MONTHLY;BYDAY=MO;\(part)=\(minInt)"
            XCTAssertThrowsError(try Recur.parse(rrule)!.validate(), part)
            XCTAssertEqual(expand(rrule), [], part)
        }
    }

    func testPlusSignedByDayOrdinalIsValid() throws {
        XCTAssertEqual(Recur.parseByDay("+1MO"), Recur.ByDay(ordinal: 1, weekday: 1))
        XCTAssertEqual(Recur.parseByDay("+53SU")?.ordinal, 53)
        XCTAssertNil(Recur.parseByDay("+MO"))
        XCTAssertNil(Recur.parseByDay("-MO"))
        XCTAssertNil(Recur.parseByDay("+-1MO"))
        XCTAssertNil(Recur.parseByDay("-+1MO"))
        XCTAssertNoThrow(try Recur.parse("FREQ=MONTHLY;BYDAY=+1MO")!.validate())
        XCTAssertEqual(expand("FREQ=MONTHLY;COUNT=2;BYDAY=+1MO"),
                       ["20240101T090000", "20240205T090000"])
    }

    // MARK: INTERVAL

    /// Large intervals that still fit the supported year range must keep
    /// their exact meaning (expected values from python-dateutil).
    func testLargeValidIntervalsKeepTheirMeaning() {
        XCTAssertEqual(expand("FREQ=DAILY;INTERVAL=100001", 2), ["20240101T090000", "22971017T090000"])
        XCTAssertEqual(expand("FREQ=WEEKLY;INTERVAL=150000", 2), ["20240101T090000", "48981020T090000"])
        XCTAssertEqual(expand("FREQ=MONTHLY;INTERVAL=100001", 2, from: "00010101T000000"),
                       ["00010101T000000", "83340601T000000"])
        XCTAssertEqual(expand("FREQ=HOURLY;INTERVAL=150000", 2), ["20240101T090000", "20410210T090000"])
        XCTAssertEqual(expand("FREQ=MINUTELY;INTERVAL=150000", 2), ["20240101T090000", "20240414T130000"])
        XCTAssertEqual(expand("FREQ=SECONDLY;INTERVAL=200000", 2), ["20240101T090000", "20240103T163320"])
    }

    /// An interval that steps past year 9999 leaves only DTSTART, for every
    /// frequency, from either end of the representable range.
    func testIntervalsBeyondTheYearRangeYieldOnlyDTSTART() {
        let freqs = ["SECONDLY", "MINUTELY", "HOURLY", "DAILY", "WEEKLY", "MONTHLY", "YEARLY"]
        for from in ["00000101T000000", "20240101T090000", "99991231T235959"] {
            for freq in freqs {
                for interval in ["9223372036854775807", "316224000000"] {
                    XCTAssertEqual(expand("FREQ=\(freq);INTERVAL=\(interval)", 3, from: from), [from],
                                   "\(freq) \(interval) from \(from)")
                }
            }
        }
    }

    func testExpansionStopsAfterYear9999() {
        XCTAssertEqual(expand("FREQ=DAILY", 3, from: "99991231T000000"), ["99991231T000000"])
        XCTAssertEqual(expand("FREQ=WEEKLY", 3, from: "99991231T000000"), ["99991231T000000"])
        XCTAssertEqual(expand("FREQ=HOURLY", 30, from: "99991231T220000"),
                       ["99991231T220000", "99991231T230000"])
    }

    // MARK: Early dates

    /// Weekdays before 1970 used to come out negative, so BYDAY and WEEKLY
    /// rules skipped ahead to 1970 (expected values from python-dateutil).
    func testRulesBefore1970() {
        XCTAssertEqual(Gregorian.dayOfWeek(year: 1969, month: 12, day: 27), 6)
        XCTAssertEqual(Gregorian.dayOfWeek(year: 1, month: 1, day: 1), 1)
        XCTAssertEqual(expand("FREQ=WEEKLY;COUNT=3;BYDAY=MO,FR", 3, from: "19650301T090000"),
                       ["19650301T090000", "19650305T090000", "19650308T090000"])
        XCTAssertEqual(expand("FREQ=MONTHLY;COUNT=3;BYDAY=-1FR", 3, from: "19500101T000000"),
                       ["19500127T000000", "19500224T000000", "19500331T000000"])
        XCTAssertEqual(expand("FREQ=YEARLY;COUNT=2;BYWEEKNO=1;BYDAY=MO", 2, from: "19000101T000000"),
                       ["19000101T000000", "19001231T000000"])
        XCTAssertEqual(expand("FREQ=DAILY;COUNT=3;BYDAY=SA", 3, from: "19691220T000000"),
                       ["19691220T000000", "19691227T000000", "19700103T000000"])
    }

    /// Year 0000 is a valid DATE; it used to be the engine's "not started"
    /// marker, and a WEEKLY rule anchored into year -1 trapped.
    func testRulesStartingInYearZero() {
        XCTAssertEqual(expand("FREQ=DAILY;COUNT=3", 3, from: "00000101T000000"),
                       ["00000101T000000", "00000102T000000", "00000103T000000"])
        XCTAssertEqual(expand("FREQ=HOURLY;COUNT=2", 3, from: "00000101T000000"),
                       ["00000101T000000", "00000101T010000"])
        // 0000-01-01 is a Saturday (proleptic Gregorian).
        XCTAssertEqual(expand("FREQ=WEEKLY;COUNT=2", 3, from: "00000101T000000"),
                       ["00000101T000000", "00000108T000000"])
    }

    // MARK: BYDAY and BYMONTHDAY masks

    /// Days of a weekly period that spill into next January count their
    /// negative month-day from January's 31 days (expected from dateutil).
    func testNegativeMonthDayInAWeekCrossingTheYear() {
        XCTAssertEqual(expand("FREQ=WEEKLY;COUNT=3;BYMONTHDAY=-28;BYDAY=SA", 3, from: "20131201T000000"),
                       ["20140104T000000", "20140201T000000", "20141004T000000"])
    }

    /// An ordinal larger than a month holds (valid in 1...53) used to index
    /// outside the year's masks.
    func testOrdinalBeyondThePeriodDoesNotTrap() {
        for rrule in ["FREQ=MONTHLY;COUNT=2;BYDAY=-10MO", "FREQ=MONTHLY;COUNT=2;BYMONTH=12;BYDAY=53MO",
                      "FREQ=YEARLY;COUNT=2;BYMONTH=1;BYDAY=-53MO", "FREQ=YEARLY;COUNT=2;BYMONTH=12;BYDAY=+53SU"] {
            XCTAssertEqual(expand(rrule), [], rrule)
        }
        XCTAssertEqual(expand("FREQ=MONTHLY;COUNT=2;BYDAY=-10MO,-1MO"), ["20240129T090000", "20240226T090000"])
    }

    /// BYDAY values are alternatives: every Monday plus the third Sunday.
    /// (python-dateutil intersects them and yields nothing; RFC 5545 lists
    /// the values as a set.)
    func testMixedOrdinalAndPlainByDayIsAUnion() {
        XCTAssertEqual(expand("FREQ=MONTHLY;COUNT=5;BYDAY=3SU,MO", 5, from: "20240101T000000"),
                       ["20240101T000000", "20240108T000000", "20240115T000000",
                        "20240121T000000", "20240122T000000"])
        XCTAssertEqual(expand("FREQ=YEARLY;COUNT=3;BYMONTH=3;BYDAY=-1SU,FR", 3, from: "20240101T000000"),
                       ["20240301T000000", "20240308T000000", "20240315T000000"])
    }

    /// An ordinal on a sub-daily BYDAY (which RFC 5545 forbids) acts as the
    /// plain weekday, as in python-dateutil, instead of dropping the filter.
    func testOrdinalByDayOnSubDailyRuleFiltersTheWeekday() {
        XCTAssertEqual(expand("FREQ=HOURLY;COUNT=3;BYDAY=1MO", 3, from: "20240102T000000"),
                       ["20240108T000000", "20240108T010000", "20240108T020000"])
    }

    // MARK: Sub-daily INTERVAL phase

    /// Skipping a day that fails the day-level parts keeps the INTERVAL
    /// phase instead of restarting at midnight (expected from dateutil).
    func testSubDailyIntervalKeepsItsPhaseAcrossSkippedDays() {
        XCTAssertEqual(expand("FREQ=MINUTELY;COUNT=3;INTERVAL=5;BYMONTHDAY=23", 3, from: "19621206T065900"),
                       ["19621223T000400", "19621223T000900", "19621223T001400"])
        XCTAssertEqual(expand("FREQ=HOURLY;COUNT=3;INTERVAL=100;BYDAY=SA,WE", 3, from: "19950310T100200"),
                       ["19950318T180200", "19950322T220200", "19950408T140200"])
        XCTAssertEqual(expand("FREQ=SECONDLY;COUNT=3;INTERVAL=13;BYMONTHDAY=-27,-28", 3, from: "19791020T170115"),
                       ["19791103T000004", "19791103T000017", "19791103T000030"])
    }

    // MARK: Unsatisfiable rules

    /// Contradictory day-level parts that pass the range checks: one full
    /// 400-year Gregorian cycle without a candidate proves there are none.
    func testImpossiblePeriodicRulesEndWithoutGivingUp() {
        let rules = ["FREQ=DAILY;BYMONTH=2;BYYEARDAY=1", "FREQ=WEEKLY;BYMONTH=2;BYYEARDAY=1",
                     "FREQ=MONTHLY;BYMONTH=2;BYYEARDAY=1", "FREQ=YEARLY;BYMONTH=2;BYYEARDAY=1",
                     "FREQ=DAILY;BYWEEKNO=1;BYMONTH=6", "FREQ=DAILY;INTERVAL=7;BYMONTH=2;BYYEARDAY=1"]
        let t0 = Date()
        for r in rules {
            var it = RecurrenceEngine(rule: Recur.parse(r)!, dtstart: start).occurrences.makeIterator()
            XCTAssertNil(it.next(), r)
            XCTAssertFalse(it.gaveUp, r)
        }
        XCTAssertLessThan(Date().timeIntervalSince(t0), 10.0)
    }

    /// The cycle check must not cut off a rule whose matches are rare.
    func testRarePeriodicRulesStillMatch() {
        // February 29 on a Monday: 2016, 2044, 2072.
        XCTAssertEqual(expand("FREQ=DAILY;BYMONTH=2;BYMONTHDAY=29;BYDAY=MO", 2, from: "20170101T000000"),
                       ["20440229T000000", "20720229T000000"])
        XCTAssertEqual(expand("FREQ=WEEKLY;BYMONTH=2;BYMONTHDAY=29;BYDAY=MO", 1, from: "20170101T000000"),
                       ["20440229T000000"])
    }

    // MARK: gaveUp through RecurrenceSet

    func testRecurrenceSetReportsGivingUp() {
        let sparse = Recur.parse("FREQ=SECONDLY;BYMONTH=2;BYMONTHDAY=29;BYYEARDAY=61")!
        var it = RecurrenceSet(dtstart: start, rule: sparse, zone: nil).occurrences.makeIterator()
        XCTAssertNil(it.next())
        XCTAssertTrue(it.gaveUp)

        var done = RecurrenceSet(dtstart: start, rule: Recur.parse("FREQ=DAILY;COUNT=1")!, zone: nil)
            .occurrences.makeIterator()
        XCTAssertNotNil(done.next())
        XCTAssertNil(done.next())
        XCTAssertFalse(done.gaveUp)
    }
}
