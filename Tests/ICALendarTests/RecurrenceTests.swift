import XCTest
@testable import ICALendar

/// Ground-truth recurrence tests, driven by docs/rfc5545-recurrence-examples.md
/// (RFC 5545 §3.8.5.3). All TZID examples use America/New_York.
final class RecurrenceTests: XCTestCase {

    // MARK: - Helpers

    /// First `n` occurrences as local `yyyy-MM-dd` strings.
    private func dates(_ rule: String, _ dtstart: String,
                       tz: String? = nil, _ n: Int = 10) -> [String] {
        let r = Recur.parse(rule)!
        let dt = ICalDateTime.parse(dtstart)!
        var zone: ResolvedZone?
        if let tz {
            let f = TimeZone(identifier: tz)!
            zone = ResolvedZone(identifier: tz) { f.secondsFromGMT(for: $0) }
        }
        let eng = RecurrenceEngine(rule: r, dtstart: dt, zone: zone)
        var out: [String] = []
        for o in eng.occurrences {
            out.append(String(format: "%04d-%02d-%02d",
                              o.local.date.year, o.local.date.month, o.local.date.day))
            if out.count == n { break }
        }
        return out
    }

    /// First `n` occurrences as local `yyyy-MM-dd HH:mm` strings.
    private func datetimes(_ rule: String, _ dtstart: String,
                           tz: String? = nil, _ n: Int = 10) -> [String] {
        let r = Recur.parse(rule)!
        let dt = ICalDateTime.parse(dtstart)!
        var zone: ResolvedZone?
        if let tz {
            let f = TimeZone(identifier: tz)!
            zone = ResolvedZone(identifier: tz) { f.secondsFromGMT(for: $0) }
        }
        let eng = RecurrenceEngine(rule: r, dtstart: dt, zone: zone)
        var out: [String] = []
        for o in eng.occurrences {
            out.append(String(format: "%04d-%02d-%02d %02d:%02d",
                              o.local.date.year, o.local.date.month, o.local.date.day,
                              o.local.time.hour, o.local.time.minute))
            if out.count == n { break }
        }
        return out
    }

    // MARK: - Daily (RFC examples 1-5)

    func testDailyCount10() {
        XCTAssertEqual(dates("FREQ=DAILY;COUNT=10", "19970902T090000", tz: "America/New_York"),
                       ["1997-09-02","1997-09-03","1997-09-04","1997-09-05","1997-09-06",
                        "1997-09-07","1997-09-08","1997-09-09","1997-09-10","1997-09-11"])
    }

    func testDailyUntilUTC() {
        // UNTIL=19971224T000000Z = Dec 23 19:00 EST; last occurrence Dec 23.
        // Sep 2 .. Dec 23 inclusive = 113 days.
        let got = dates("FREQ=DAILY;UNTIL=19971224T000000Z", "19970902T090000",
                        tz: "America/New_York", 113)
        XCTAssertEqual(got.first, "1997-09-02")
        XCTAssertEqual(got.last, "1997-12-23")
        XCTAssertEqual(got.count, 113)
    }

    func testDailyInterval2() {
        XCTAssertEqual(dates("FREQ=DAILY;INTERVAL=2", "19970902T090000",
                             tz: "America/New_York", 5),
                       ["1997-09-02","1997-09-04","1997-09-06","1997-09-08","1997-09-10"])
    }

    func testDailyInterval10Count5() {
        XCTAssertEqual(dates("FREQ=DAILY;INTERVAL=10;COUNT=5", "19970902T090000",
                             tz: "America/New_York"),
                       ["1997-09-02","1997-09-12","1997-09-22","1997-10-02","1997-10-12"])
    }

    func testYearlyJanuaryEveryDay() {
        // Every day in January, 3 years.
        let got = dates("FREQ=YEARLY;UNTIL=20000131T140000Z;BYMONTH=1;BYDAY=SU,MO,TU,WE,TH,FR,SA",
                        "19980101T090000", tz: "America/New_York", 6)
        XCTAssertEqual(got, ["1998-01-01","1998-01-02","1998-01-03","1998-01-04",
                             "1998-01-05","1998-01-06"])
    }

    // MARK: - Weekly (RFC examples 6-11)

    func testWeeklyCount10() {
        XCTAssertEqual(dates("FREQ=WEEKLY;COUNT=10", "19970902T090000", tz: "America/New_York"),
                       ["1997-09-02","1997-09-09","1997-09-16","1997-09-23","1997-09-30",
                        "1997-10-07","1997-10-14","1997-10-21","1997-10-28","1997-11-04"])
    }

    func testWeeklyUntilUTC() {
        let got = dates("FREQ=WEEKLY;UNTIL=19971224T000000Z", "19970902T090000",
                        tz: "America/New_York", 14)
        XCTAssertEqual(got, ["1997-09-02","1997-09-09","1997-09-16","1997-09-23","1997-09-30",
                             "1997-10-07","1997-10-14","1997-10-21","1997-10-28","1997-11-04",
                             "1997-11-11","1997-11-18","1997-11-25","1997-12-02"])
        XCTAssertEqual(dates("FREQ=WEEKLY;UNTIL=19971224T000000Z", "19970902T090000",
                             tz: "America/New_York", 17).suffix(3),
                       ["1997-12-09","1997-12-16","1997-12-23"])
    }

    func testWeeklyByDayUntil() {
        // Weekly on Tue and Thu until Oct 7.
        let got = dates("FREQ=WEEKLY;UNTIL=19971007T000000Z;WKST=SU;BYDAY=TU,TH",
                        "19970902T090000", tz: "America/New_York", 10)
        XCTAssertEqual(got, ["1997-09-02","1997-09-04","1997-09-09","1997-09-11",
                             "1997-09-16","1997-09-18","1997-09-23","1997-09-25",
                             "1997-09-30","1997-10-02"])
    }

    func testWeeklyByDayCount() {
        // Every other week on Tue and Thu, 8 occurrences.
        let got = dates("FREQ=WEEKLY;INTERVAL=2;COUNT=8;WKST=SU;BYDAY=TU,TH",
                        "19970902T090000", tz: "America/New_York")
        XCTAssertEqual(got, ["1997-09-02","1997-09-04","1997-09-16","1997-09-18",
                             "1997-09-30","1997-10-02","1997-10-14","1997-10-16"])
    }

    // MARK: - Monthly (RFC examples 12-20)

    func testMonthlyFirstFriday() {
        XCTAssertEqual(dates("FREQ=MONTHLY;COUNT=10;BYDAY=1FR", "19970905T090000",
                             tz: "America/New_York"),
                       ["1997-09-05","1997-10-03","1997-11-07","1997-12-05","1998-01-02",
                        "1998-02-06","1998-03-06","1998-04-03","1998-05-01","1998-06-05"])
    }

    func testMonthlyFirstLastSunday() {
        XCTAssertEqual(dates("FREQ=MONTHLY;INTERVAL=2;COUNT=10;BYDAY=1SU,-1SU",
                             "19970907T090000", tz: "America/New_York"),
                       ["1997-09-07","1997-09-28","1997-11-02","1997-11-30","1998-01-04",
                        "1998-01-25","1998-03-01","1998-03-29","1998-05-03","1998-05-31"])
    }

    func testMonthlySecondToLastMonday() {
        XCTAssertEqual(dates("FREQ=MONTHLY;COUNT=6;BYDAY=-2MO", "19970922T090000",
                             tz: "America/New_York"),
                       ["1997-09-22","1997-10-20","1997-11-17","1997-12-22","1998-01-19",
                        "1998-02-16"])
    }

    func testMonthlyThirdToLastDay() {
        XCTAssertEqual(dates("FREQ=MONTHLY;BYMONTHDAY=-3", "19970928T090000",
                             tz: "America/New_York", 6),
                       ["1997-09-28","1997-10-29","1997-11-28","1997-12-29","1998-01-29",
                        "1998-02-26"])
    }

    func testMonthly2ndAnd15th() {
        XCTAssertEqual(dates("FREQ=MONTHLY;COUNT=10;BYMONTHDAY=2,15", "19970902T090000",
                             tz: "America/New_York"),
                       ["1997-09-02","1997-09-15","1997-10-02","1997-10-15","1997-11-02",
                        "1997-11-15","1997-12-02","1997-12-15","1998-01-02","1998-01-15"])
    }

    func testMonthlyFirstAndLastDay() {
        XCTAssertEqual(dates("FREQ=MONTHLY;COUNT=10;BYMONTHDAY=1,-1", "19970930T090000",
                             tz: "America/New_York"),
                       ["1997-09-30","1997-10-01","1997-10-31","1997-11-01","1997-11-30",
                        "1997-12-01","1997-12-31","1998-01-01","1998-01-31","1998-02-01"])
    }

    func testMonthlyEvery18Months() {
        // Every 18 months on the 10th-15th.
        let got = dates("FREQ=MONTHLY;INTERVAL=18;COUNT=10;BYMONTHDAY=10,11,12,13,14,15",
                        "19970910T090000", tz: "America/New_York", 10)
        XCTAssertEqual(got, ["1997-09-10","1997-09-11","1997-09-12","1997-09-13",
                             "1997-09-14","1997-09-15","1999-03-10","1999-03-11",
                             "1999-03-12","1999-03-13"])
    }

    func testMonthlyEveryTuesdayEveryOtherMonth() {
        let got = dates("FREQ=MONTHLY;INTERVAL=2;BYDAY=TU", "19970902T090000",
                        tz: "America/New_York", 10)
        XCTAssertEqual(got, ["1997-09-02","1997-09-09","1997-09-16","1997-09-23",
                             "1997-09-30","1997-11-04","1997-11-11","1997-11-18",
                             "1997-11-25","1998-01-06"])
    }

    // MARK: - Yearly (RFC examples 21-27)

    func testYearlyJuneJuly() {
        XCTAssertEqual(dates("FREQ=YEARLY;COUNT=10;BYMONTH=6,7", "19970610T090000",
                             tz: "America/New_York"),
                       ["1997-06-10","1997-07-10","1998-06-10","1998-07-10","1999-06-10",
                        "1999-07-10","2000-06-10","2000-07-10","2001-06-10","2001-07-10"])
    }

    func testYearlyEveryOtherYearJanFebMar() {
        XCTAssertEqual(dates("FREQ=YEARLY;INTERVAL=2;COUNT=10;BYMONTH=1,2,3",
                             "19970310T090000", tz: "America/New_York"),
                       ["1997-03-10","1999-01-10","1999-02-10","1999-03-10","2001-01-10",
                        "2001-02-10","2001-03-10","2003-01-10","2003-02-10","2003-03-10"])
    }

    func testYearlyEveryThirdYearYearDays() {
        XCTAssertEqual(dates("FREQ=YEARLY;INTERVAL=3;COUNT=10;BYYEARDAY=1,100,200",
                             "19970101T090000", tz: "America/New_York"),
                       ["1997-01-01","1997-04-10","1997-07-19","2000-01-01","2000-04-09",
                        "2000-07-18","2003-01-01","2003-04-10","2003-07-19","2006-01-01"])
    }

    func testYearly20thMonday() {
        XCTAssertEqual(dates("FREQ=YEARLY;BYDAY=20MO", "19970519T090000",
                             tz: "America/New_York", 3),
                       ["1997-05-19","1998-05-18","1999-05-17"])
    }

    func testYearlyWeekNo20Monday() {
        XCTAssertEqual(dates("FREQ=YEARLY;BYWEEKNO=20;BYDAY=MO", "19970512T090000",
                             tz: "America/New_York", 3),
                       ["1997-05-12","1998-05-11","1999-05-17"])
    }

    func testYearlyThursdaysInMarch() {
        let got = dates("FREQ=YEARLY;BYMONTH=3;BYDAY=TH", "19970313T090000",
                        tz: "America/New_York", 6)
        XCTAssertEqual(got, ["1997-03-13","1997-03-20","1997-03-27","1998-03-05",
                             "1998-03-12","1998-03-19"])
    }

    func testYearlyThursdaysJunJulAug() {
        let got = dates("FREQ=YEARLY;BYDAY=TH;BYMONTH=6,7,8", "19970605T090000",
                        tz: "America/New_York", 8)
        XCTAssertEqual(got, ["1997-06-05","1997-06-12","1997-06-19","1997-06-26",
                             "1997-07-03","1997-07-10","1997-07-17","1997-07-24"])
    }

    // MARK: - Combination (RFC examples 28-31)

    func testFridayThe13th() {
        // BYDAY=FR AND BYMONTHDAY=13.
        let got = dates("FREQ=MONTHLY;BYDAY=FR;BYMONTHDAY=13", "19970902T090000",
                        tz: "America/New_York", 5)
        XCTAssertEqual(got, ["1998-02-13","1998-03-13","1998-11-13","1999-08-13",
                             "2000-10-13"])
    }

    func testFirstSaturdayAfterFirstSunday() {
        let got = dates("FREQ=MONTHLY;BYDAY=SA;BYMONTHDAY=7,8,9,10,11,12,13",
                        "19970913T090000", tz: "America/New_York", 5)
        XCTAssertEqual(got, ["1997-09-13","1997-10-11","1997-11-08","1997-12-13",
                             "1998-01-10"])
    }

    func testElectionDay() {
        let got = dates("FREQ=YEARLY;INTERVAL=4;BYMONTH=11;BYDAY=TU;BYMONTHDAY=2,3,4,5,6,7,8",
                        "19961105T090000", tz: "America/New_York", 3)
        XCTAssertEqual(got, ["1996-11-05","2000-11-07","2004-11-02"])
    }

    func testThirdInstanceBySetPos() {
        // 3rd Tue/Wed/Thu of each month: Sep 4, Oct 7, Nov 6.
        XCTAssertEqual(dates("FREQ=MONTHLY;COUNT=3;BYDAY=TU,WE,TH;BYSETPOS=3",
                             "19970904T090000", tz: "America/New_York"),
                       ["1997-09-04","1997-10-07","1997-11-06"])
    }

    // MARK: - Sub-daily (RFC examples 32-35)

    func testMinutelyInterval10() {
        XCTAssertEqual(datetimes("FREQ=MINUTELY;INTERVAL=10;COUNT=6", "19980101T090000Z"),
                       ["1998-01-01 09:00","1998-01-01 09:10","1998-01-01 09:20",
                        "1998-01-01 09:30","1998-01-01 09:40","1998-01-01 09:50"])
    }

    func testMinutelyByMinute() {
        XCTAssertEqual(datetimes("FREQ=MINUTELY;INTERVAL=15;COUNT=6;BYMINUTE=0,15,30,45",
                                 "19980101T090000Z"),
                       ["1998-01-01 09:00","1998-01-01 09:15","1998-01-01 09:30",
                        "1998-01-01 09:45","1998-01-01 10:00","1998-01-01 10:15"])
    }

    func testMinutelyByHour() {
        // BYHOUR=10 filters the stepped clock: after 10:45 the next matching
        // step is the next day's 10:00 (11:00 is not in BYHOUR).
        XCTAssertEqual(datetimes("FREQ=MINUTELY;INTERVAL=15;COUNT=6;BYHOUR=10;BYMINUTE=0,15,30,45",
                                 "19980101T100000Z"),
                       ["1998-01-01 10:00","1998-01-01 10:15","1998-01-01 10:30",
                        "1998-01-01 10:45","1998-01-02 10:00","1998-01-02 10:15"])
    }

    func testMinutelyByHourRange() {
        XCTAssertEqual(datetimes("FREQ=MINUTELY;INTERVAL=15;COUNT=6;BYHOUR=10,11;BYMINUTE=0,15,30,45",
                                 "19980101T100000Z"),
                       ["1998-01-01 10:00","1998-01-01 10:15","1998-01-01 10:30",
                        "1998-01-01 10:45","1998-01-01 11:00","1998-01-01 11:15"])
    }

    // MARK: - Gregorian date math

    func testDayOfWeek() {
        XCTAssertEqual(Gregorian.dayOfWeek(year: 1997, month: 9, day: 2), 2)  // Tue
        XCTAssertEqual(Gregorian.dayOfWeek(year: 2000, month: 1, day: 1), 6)  // Sat
        XCTAssertEqual(Gregorian.dayOfWeek(year: 1970, month: 1, day: 1), 4)  // Thu
        XCTAssertEqual(Gregorian.dayOfWeek(year: 2007, month: 3, day: 11), 0) // Sun
    }

    func testIsoWeekNumber() {
        XCTAssertEqual(Gregorian.isoWeekNumber(year: 1997, month: 1, day: 1), 1)
        XCTAssertEqual(Gregorian.isoWeekNumber(year: 1999, month: 12, day: 31), 52)
        XCTAssertEqual(Gregorian.isoWeekNumber(year: 2004, month: 12, day: 27), 53)
        XCTAssertEqual(Gregorian.isoWeekNumber(year: 1998, month: 1, day: 1), 1)
        XCTAssertEqual(Gregorian.isoWeekNumber(year: 1997, month: 5, day: 12), 20)
        XCTAssertEqual(Gregorian.isoWeekNumber(year: 1998, month: 5, day: 11), 20)
        XCTAssertEqual(Gregorian.isoWeekNumber(year: 1999, month: 5, day: 17), 20)
    }

    func testDaysInMonthAndLeap() {
        XCTAssertEqual(Gregorian.daysInMonth(year: 2000, month: 2), 29)
        XCTAssertEqual(Gregorian.daysInMonth(year: 1900, month: 2), 28)
        XCTAssertEqual(Gregorian.daysInMonth(year: 2024, month: 2), 29)
        XCTAssertTrue(Gregorian.isLeap(2000))
        XCTAssertFalse(Gregorian.isLeap(1900))
    }

    func testDateForDayOfYear() {
        XCTAssertEqual(Gregorian.date(forDayOfYear: 1997, dayOfYear: 100)?.day, 10)
        XCTAssertEqual(Gregorian.date(forDayOfYear: 2000, dayOfYear: 100)?.day, 9)
        XCTAssertEqual(Gregorian.date(forDayOfYear: 1997, dayOfYear: 200)?.day, 19)
        XCTAssertNil(Gregorian.date(forDayOfYear: 1997, dayOfYear: 366))
    }

    // MARK: - DST behavior

    func testDstGapSkipped() {
        // Daily at 02:30 America/New_York across the 2007 spring-forward (Mar 11).
        // 02:30 on Mar 11 does not exist, so it is skipped and does not count
        // toward COUNT (RFC 5545 3.8.5.3: nonexistent local times are ignored).
        let got = dates("FREQ=DAILY;COUNT=5", "20070310T023000", tz: "America/New_York")
        XCTAssertEqual(got, ["2007-03-10","2007-03-12","2007-03-13","2007-03-14",
                             "2007-03-15"])
    }

    func testUtcDtstartAnchoredToZone() {
        // UTC DTSTART converted to the zone's local wall clock.
        // 07:30 UTC on 2007-03-11 is 03:30 EDT (DST began 07:00 UTC that day).
        let got = datetimes("FREQ=DAILY;COUNT=2", "20070311T073000Z", tz: "America/New_York")
        XCTAssertEqual(got, ["2007-03-11 03:30","2007-03-12 03:30"])
    }
}
