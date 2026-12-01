import XCTest
@testable import ICALendar

/// RFC 5545 §3.8.5.3 recurrence examples, checked against python-dateutil 4.0.0
/// ground truth (see docs/rfc5545-recurrence-examples.md). TZID examples use
/// America/New_York; sub-daily examples use UTC.
final class RFCRecurrenceExampleTests: XCTestCase {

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

    func testEx01DailyCount10() {
        XCTAssertEqual(dates("FREQ=DAILY;COUNT=10", "19970902T090000", tz: "America/New_York"),
                       ["1997-09-02","1997-09-03","1997-09-04","1997-09-05","1997-09-06",
                        "1997-09-07","1997-09-08","1997-09-09","1997-09-10","1997-09-11"])
    }

    func testEx02DailyUntil() {
        // 113 occurrences, Sep 2 .. Dec 23 1997.
        let got = dates("FREQ=DAILY;UNTIL=19971224T000000Z", "19970902T090000", tz: "America/New_York", 200)
        XCTAssertEqual(got.count, 113)
        XCTAssertEqual(got.first, "1997-09-02")
        XCTAssertEqual(got.last, "1997-12-23")
    }

    func testEx03EveryOtherDay() {
        XCTAssertEqual(dates("FREQ=DAILY;INTERVAL=2", "19970902T090000", tz: "America/New_York", 20),
                       ["1997-09-02","1997-09-04","1997-09-06","1997-09-08","1997-09-10",
                        "1997-09-12","1997-09-14","1997-09-16","1997-09-18","1997-09-20",
                        "1997-09-22","1997-09-24","1997-09-26","1997-09-28","1997-09-30",
                        "1997-10-02","1997-10-04","1997-10-06","1997-10-08","1997-10-10"])
    }

    func testEx04Every10DaysCount5() {
        XCTAssertEqual(dates("FREQ=DAILY;INTERVAL=10;COUNT=5", "19970902T090000", tz: "America/New_York"),
                       ["1997-09-02","1997-09-12","1997-09-22","1997-10-02","1997-10-12"])
    }

    func testEx05EveryDayInJanuary3Years() {
        // Jan 1-31 of 1998, 1999, 2000 = 93 days.
        let got = dates("FREQ=YEARLY;UNTIL=20000131T140000Z;BYMONTH=1;BYDAY=SU,MO,TU,WE,TH,FR,SA",
                        "19980101T090000", tz: "America/New_York", 200)
        XCTAssertEqual(got.count, 93)
        XCTAssertEqual(got.first, "1998-01-01")
        XCTAssertEqual(got.last, "2000-01-31")
    }

    // MARK: - Weekly (RFC examples 6-11)

    func testEx06WeeklyCount10() {
        XCTAssertEqual(dates("FREQ=WEEKLY;COUNT=10", "19970902T090000", tz: "America/New_York"),
                       ["1997-09-02","1997-09-09","1997-09-16","1997-09-23","1997-09-30",
                        "1997-10-07","1997-10-14","1997-10-21","1997-10-28","1997-11-04"])
    }

    func testEx07WeeklyUntil() {
        let got = dates("FREQ=WEEKLY;UNTIL=19971224T000000Z", "19970902T090000", tz: "America/New_York", 20)
        XCTAssertEqual(got.count, 17)
        XCTAssertEqual(got.first, "1997-09-02")
        XCTAssertEqual(got.last, "1997-12-23")
    }

    func testEx08EveryOtherWeek() {
        XCTAssertEqual(dates("FREQ=WEEKLY;INTERVAL=2;WKST=SU", "19970902T090000", tz: "America/New_York", 16),
                       ["1997-09-02","1997-09-16","1997-09-30","1997-10-14","1997-10-28",
                        "1997-11-11","1997-11-25","1997-12-09","1997-12-23","1998-01-06",
                        "1998-01-20","1998-02-03","1998-02-17","1998-03-03","1998-03-17","1998-03-31"])
    }

    func testEx09WeeklyTuThUntil() {
        XCTAssertEqual(dates("FREQ=WEEKLY;UNTIL=19971007T000000Z;WKST=SU;BYDAY=TU,TH",
                             "19970902T090000", tz: "America/New_York", 12),
                       ["1997-09-02","1997-09-04","1997-09-09","1997-09-11","1997-09-16",
                        "1997-09-18","1997-09-23","1997-09-25","1997-09-30","1997-10-02"])
    }

    func testEx10EveryOtherWeekMoWeFr() {
        XCTAssertEqual(dates("FREQ=WEEKLY;INTERVAL=2;UNTIL=19971224T000000Z;WKST=SU;BYDAY=MO,WE,FR",
                             "19970901T090000", tz: "America/New_York", 30),
                       ["1997-09-01","1997-09-03","1997-09-05","1997-09-15","1997-09-17",
                        "1997-09-19","1997-09-29","1997-10-01","1997-10-03","1997-10-13",
                        "1997-10-15","1997-10-17","1997-10-27","1997-10-29","1997-10-31",
                        "1997-11-10","1997-11-12","1997-11-14","1997-11-24","1997-11-26",
                        "1997-11-28","1997-12-08","1997-12-10","1997-12-12","1997-12-22"])
    }

    func testEx11EveryOtherWeekTuThCount8() {
        XCTAssertEqual(dates("FREQ=WEEKLY;INTERVAL=2;COUNT=8;WKST=SU;BYDAY=TU,TH",
                             "19970902T090000", tz: "America/New_York"),
                       ["1997-09-02","1997-09-04","1997-09-16","1997-09-18","1997-09-30",
                        "1997-10-02","1997-10-14","1997-10-16"])
    }

    // MARK: - Monthly (RFC examples 12-20)

    func testEx12MonthlyFirstFridayCount10() {
        XCTAssertEqual(dates("FREQ=MONTHLY;COUNT=10;BYDAY=1FR", "19970905T090000", tz: "America/New_York"),
                       ["1997-09-05","1997-10-03","1997-11-07","1997-12-05","1998-01-02",
                        "1998-02-06","1998-03-06","1998-04-03","1998-05-01","1998-06-05"])
    }

    func testEx13MonthlyFirstFridayUntil() {
        XCTAssertEqual(dates("FREQ=MONTHLY;UNTIL=19971224T000000Z;BYDAY=1FR",
                             "19970905T090000", tz: "America/New_York", 6),
                       ["1997-09-05","1997-10-03","1997-11-07","1997-12-05"])
    }

    func testEx14EveryOtherMonthFirstLastSunday() {
        XCTAssertEqual(dates("FREQ=MONTHLY;INTERVAL=2;COUNT=10;BYDAY=1SU,-1SU",
                             "19970907T090000", tz: "America/New_York"),
                       ["1997-09-07","1997-09-28","1997-11-02","1997-11-30","1998-01-04",
                        "1998-01-25","1998-03-01","1998-03-29","1998-05-03","1998-05-31"])
    }

    func testEx15MonthlySecondToLastMonday() {
        XCTAssertEqual(dates("FREQ=MONTHLY;COUNT=6;BYDAY=-2MO", "19970922T090000", tz: "America/New_York"),
                       ["1997-09-22","1997-10-20","1997-11-17","1997-12-22","1998-01-19","1998-02-16"])
    }

    func testEx16MonthlyThirdToLastDay() {
        XCTAssertEqual(dates("FREQ=MONTHLY;BYMONTHDAY=-3", "19970928T090000", tz: "America/New_York", 6),
                       ["1997-09-28","1997-10-29","1997-11-28","1997-12-29","1998-01-29","1998-02-26"])
    }

    func testEx17Monthly2ndAnd15th() {
        XCTAssertEqual(dates("FREQ=MONTHLY;COUNT=10;BYMONTHDAY=2,15", "19970902T090000", tz: "America/New_York"),
                       ["1997-09-02","1997-09-15","1997-10-02","1997-10-15","1997-11-02",
                        "1997-11-15","1997-12-02","1997-12-15","1998-01-02","1998-01-15"])
    }

    func testEx18MonthlyFirstAndLastDay() {
        XCTAssertEqual(dates("FREQ=MONTHLY;COUNT=10;BYMONTHDAY=1,-1", "19970930T090000", tz: "America/New_York"),
                       ["1997-09-30","1997-10-01","1997-10-31","1997-11-01","1997-11-30",
                        "1997-12-01","1997-12-31","1998-01-01","1998-01-31","1998-02-01"])
    }

    func testEx19Every18Months10thTo15th() {
        XCTAssertEqual(dates("FREQ=MONTHLY;INTERVAL=18;COUNT=10;BYMONTHDAY=10,11,12,13,14,15",
                             "19970910T090000", tz: "America/New_York"),
                       ["1997-09-10","1997-09-11","1997-09-12","1997-09-13","1997-09-14",
                        "1997-09-15","1999-03-10","1999-03-11","1999-03-12","1999-03-13"])
    }

    func testEx20EveryTuesdayEveryOtherMonth() {
        XCTAssertEqual(dates("FREQ=MONTHLY;INTERVAL=2;BYDAY=TU", "19970902T090000", tz: "America/New_York", 16),
                       ["1997-09-02","1997-09-09","1997-09-16","1997-09-23","1997-09-30",
                        "1997-11-04","1997-11-11","1997-11-18","1997-11-25","1998-01-06",
                        "1998-01-13","1998-01-20","1998-01-27","1998-03-03","1998-03-10","1998-03-17"])
    }

    // MARK: - Yearly (RFC examples 21-30)

    func testEx21YearlyJuneJuly() {
        XCTAssertEqual(dates("FREQ=YEARLY;COUNT=10;BYMONTH=6,7", "19970610T090000", tz: "America/New_York"),
                       ["1997-06-10","1997-07-10","1998-06-10","1998-07-10","1999-06-10",
                        "1999-07-10","2000-06-10","2000-07-10","2001-06-10","2001-07-10"])
    }

    func testEx22EveryOtherYearJanFebMar() {
        XCTAssertEqual(dates("FREQ=YEARLY;INTERVAL=2;COUNT=10;BYMONTH=1,2,3", "19970310T090000", tz: "America/New_York"),
                       ["1997-03-10","1999-01-10","1999-02-10","1999-03-10","2001-01-10",
                        "2001-02-10","2001-03-10","2003-01-10","2003-02-10","2003-03-10"])
    }

    func testEx23EveryThirdYearDay1_100_200() {
        XCTAssertEqual(dates("FREQ=YEARLY;INTERVAL=3;COUNT=10;BYYEARDAY=1,100,200",
                             "19970101T090000", tz: "America/New_York"),
                       ["1997-01-01","1997-04-10","1997-07-19","2000-01-01","2000-04-09",
                        "2000-07-18","2003-01-01","2003-04-10","2003-07-19","2006-01-01"])
    }

    func testEx24Every20thMonday() {
        XCTAssertEqual(dates("FREQ=YEARLY;BYDAY=20MO", "19970519T090000", tz: "America/New_York", 3),
                       ["1997-05-19","1998-05-18","1999-05-17"])
    }

    func testEx25MondayOfWeek20() {
        XCTAssertEqual(dates("FREQ=YEARLY;BYWEEKNO=20;BYDAY=MO", "19970512T090000", tz: "America/New_York", 3),
                       ["1997-05-12","1998-05-11","1999-05-17"])
    }

    func testEx26EveryThursdayInMarch() {
        XCTAssertEqual(dates("FREQ=YEARLY;BYMONTH=3;BYDAY=TH", "19970313T090000", tz: "America/New_York", 12),
                       ["1997-03-13","1997-03-20","1997-03-27","1998-03-05","1998-03-12",
                        "1998-03-19","1998-03-26","1999-03-04","1999-03-11","1999-03-18",
                        "1999-03-25","2000-03-02"])
    }

    func testEx27EveryThursdayJunJulAug() {
        XCTAssertEqual(dates("FREQ=YEARLY;BYDAY=TH;BYMONTH=6,7,8", "19970605T090000", tz: "America/New_York", 16),
                       ["1997-06-05","1997-06-12","1997-06-19","1997-06-26","1997-07-03",
                        "1997-07-10","1997-07-17","1997-07-24","1997-07-31","1997-08-07",
                        "1997-08-14","1997-08-21","1997-08-28","1998-06-04","1998-06-11","1998-06-18"])
    }

    func testEx28FridayThe13th() {
        // AND of BYDAY=FR and BYMONTHDAY=13.
        XCTAssertEqual(dates("FREQ=MONTHLY;BYDAY=FR;BYMONTHDAY=13", "19970902T090000", tz: "America/New_York", 5),
                       ["1998-02-13","1998-03-13","1998-11-13","1999-08-13","2000-10-13"])
    }

    func testEx29FirstSaturdayAfterFirstSunday() {
        XCTAssertEqual(dates("FREQ=MONTHLY;BYDAY=SA;BYMONTHDAY=7,8,9,10,11,12,13",
                             "19970913T090000", tz: "America/New_York"),
                       ["1997-09-13","1997-10-11","1997-11-08","1997-12-13","1998-01-10",
                        "1998-02-07","1998-03-07","1998-04-11","1998-05-09","1998-06-13"])
    }

    func testEx30ElectionDay() {
        XCTAssertEqual(dates("FREQ=YEARLY;INTERVAL=4;BYMONTH=11;BYDAY=TU;BYMONTHDAY=2,3,4,5,6,7,8",
                             "19961105T090000", tz: "America/New_York", 3),
                       ["1996-11-05","2000-11-07","2004-11-02"])
    }

    func testEx31ThirdInstanceTuWeTh() {
        XCTAssertEqual(dates("FREQ=MONTHLY;COUNT=3;BYDAY=TU,WE,TH;BYSETPOS=3",
                             "19970904T090000", tz: "America/New_York"),
                       ["1997-09-04","1997-10-07","1997-11-06"])
    }

    // MARK: - Sub-daily (RFC examples 32-35, UTC)

    func testEx32Every10Minutes() {
        XCTAssertEqual(datetimes("FREQ=MINUTELY;INTERVAL=10;COUNT=6", "19980101T090000Z"),
                       ["1998-01-01 09:00","1998-01-01 09:10","1998-01-01 09:20",
                        "1998-01-01 09:30","1998-01-01 09:40","1998-01-01 09:50"])
    }

    func testEx33Every15MinutesByMinute() {
        XCTAssertEqual(datetimes("FREQ=MINUTELY;INTERVAL=15;COUNT=6;BYMINUTE=0,15,30,45", "19980101T090000Z"),
                       ["1998-01-01 09:00","1998-01-01 09:15","1998-01-01 09:30",
                        "1998-01-01 09:45","1998-01-01 10:00","1998-01-01 10:15"])
    }

    func testEx34Every15MinutesByHour() {
        // BYHOUR=10 filters the stepped clock: after 10:45 the next matching
        // time is the following day's 10:00 (dateutil ground truth).
        XCTAssertEqual(datetimes("FREQ=MINUTELY;INTERVAL=15;COUNT=6;BYHOUR=10;BYMINUTE=0,15,30,45",
                                 "19980101T100000Z"),
                       ["1998-01-01 10:00","1998-01-01 10:15","1998-01-01 10:30",
                        "1998-01-01 10:45","1998-01-02 10:00","1998-01-02 10:15"])
    }

    func testEx35Every15MinutesByHourRange() {
        XCTAssertEqual(datetimes("FREQ=MINUTELY;INTERVAL=15;COUNT=6;BYHOUR=10,11;BYMINUTE=0,15,30,45",
                                 "19980101T100000Z"),
                       ["1998-01-01 10:00","1998-01-01 10:15","1998-01-01 10:30",
                        "1998-01-01 10:45","1998-01-01 11:00","1998-01-01 11:15"])
    }
}
