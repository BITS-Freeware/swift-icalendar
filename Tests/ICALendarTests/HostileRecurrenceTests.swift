import XCTest
@testable import ICALendar

/// Extreme or invalid RRULE values must neither trap nor burn CPU.
final class HostileRecurrenceTests: XCTestCase {
    private let start = ICalDateTime.parse("20240101T090000")!

    private func first(_ rrule: String, _ n: Int = 3) -> [Occurrence] {
        let rule = Recur.parse(rrule)!
        return Array(RecurrenceEngine(rule: rule, dtstart: start).occurrences.prefix(n))
    }

    func testHugeIntervalsDoNotTrap() {
        let big = "9223372036854775807"
        for freq in ["SECONDLY", "MINUTELY", "HOURLY", "DAILY", "WEEKLY", "MONTHLY", "YEARLY"] {
            let occ = first("FREQ=\(freq);INTERVAL=\(big)")
            XCTAssertEqual(occ.first?.local, start, freq)
        }
    }

    func testNonPositiveIntervalsDoNotTrapOrStall() {
        for interval in ["-5", "0", "-9223372036854775808"] {
            for freq in ["SECONDLY", "MINUTELY", "HOURLY", "DAILY"] {
                let occ = first("FREQ=\(freq);INTERVAL=\(interval)")
                XCTAssertEqual(occ.count, 3, "\(freq) \(interval)")
                XCTAssertEqual(Set(occ.map { $0.local.description }).count, 3,
                               "\(freq) \(interval) must advance")
            }
        }
    }

    func testValidateRejectsBadInterval() {
        XCTAssertThrowsError(try Recur.parse("FREQ=HOURLY;INTERVAL=0")!.validate())
        XCTAssertThrowsError(try Recur.parse("FREQ=HOURLY;INTERVAL=-5")!.validate())
        XCTAssertNoThrow(try Recur.parse("FREQ=HOURLY;INTERVAL=2")!.validate())
    }

    func testValidateRejectsOutOfRangeParts() {
        for bad in ["BYSETPOS=0", "BYMONTH=13", "BYHOUR=24", "BYMINUTE=60", "BYSECOND=61",
                    "BYMONTHDAY=32", "BYMONTHDAY=0", "BYYEARDAY=367", "BYWEEKNO=54",
                    "BYDAY=99999999999MO", "BYMONTH=x"] {
            XCTAssertThrowsError(try Recur.parse("FREQ=MONTHLY;\(bad)")!.validate(), bad)
        }
        XCTAssertNoThrow(try Recur.parse("FREQ=MONTHLY;BYDAY=-1FR;BYSETPOS=-1;BYMONTHDAY=-31")!.validate())
    }

    func testExtremeSignedByPartsDoNotTrap() {
        let parts = ["BYMONTHDAY", "BYYEARDAY", "BYWEEKNO", "BYSETPOS"]
        for part in parts {
            for v in ["-9223372036854775808", "9223372036854775807"] {
                let r = "FREQ=YEARLY;\(part)=\(v)"
                XCTAssertThrowsError(try Recur.parse(r)!.validate(), r)
                XCTAssertTrue(first(r).isEmpty, r)
            }
        }
    }

    func testBySetPosZeroYieldsNothing() {
        XCTAssertTrue(first("FREQ=MONTHLY;BYDAY=MO,TU;BYSETPOS=0").isEmpty)
    }

    func testImpossibleRulesFinishFast() {
        let rules = ["FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=31", "FREQ=MONTHLY;BYMONTHDAY=32",
                     "FREQ=SECONDLY;BYMONTH=2;BYMONTHDAY=30"]
        let t0 = Date()
        for r in rules {
            XCTAssertTrue(first(r).isEmpty, r)
            XCTAssertThrowsError(try Recur.parse(r)!.validate(), r)
        }
        XCTAssertLessThan(Date().timeIntervalSince(t0), 1.0)
    }

    func testSparseRuleReportsGivingUp() {
        // Contradictory day-level parts that pass range checks make the search run
        // into the internal iteration cap.
        let rule = Recur.parse("FREQ=SECONDLY;BYMONTH=2;BYMONTHDAY=29;BYYEARDAY=61")!
        var it = RecurrenceEngine(rule: rule, dtstart: start).occurrences.makeIterator()
        _ = it.next()
        XCTAssertTrue(it.gaveUp)
        // A rule that simply ends does not report giving up.
        var done = RecurrenceEngine(rule: Recur.parse("FREQ=DAILY;COUNT=1")!, dtstart: start)
            .occurrences.makeIterator()
        XCTAssertNotNil(done.next())
        XCTAssertNil(done.next())
        XCTAssertFalse(done.gaveUp)
    }
}
