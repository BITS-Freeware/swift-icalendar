import XCTest
import Foundation
@testable import ICALendar

final class ValueTypesTests: XCTestCase {
    // MARK: DATE

    func testDateParse() {
        XCTAssertEqual(ICalDate.parse("20260115")?.year, 2026)
        XCTAssertEqual(ICalDate.parse("20260115")?.month, 1)
        XCTAssertEqual(ICalDate.parse("20260115")?.day, 15)
    }

    func testDateSerialize() {
        XCTAssertEqual(ICalDate(year: 2026, month: 1, day: 5).description, "20260105")
    }

    func testDateInvalid() {
        XCTAssertNil(ICalDate.parse("20261301"))   // month 13
        XCTAssertNil(ICalDate.parse("20260230"))   // Feb 30
        XCTAssertNil(ICalDate.parse("20260001"))   // month 0
        XCTAssertNil(ICalDate.parse("20260100"))   // day 0
        XCTAssertNil(ICalDate.parse("2026011"))    // too short
        XCTAssertNil(ICalDate.parse("202601151"))  // too long
        XCTAssertNil(ICalDate.parse("abcd1234"))   // non-numeric
    }

    func testDateLeapYear() {
        XCTAssertNotNil(ICalDate.parse("20240229")) // 2024 is a leap year
        XCTAssertNil(ICalDate.parse("20230229"))    // 2023 is not
        XCTAssertNotNil(ICalDate.parse("20000229")) // 2000 is a leap year (div by 400)
        XCTAssertNil(ICalDate.parse("19000229"))    // 1900 is not (div by 100)
    }

    // MARK: TIME

    func testTimeParse() {
        let t = ICalTime.parse("235959")
        XCTAssertEqual(t?.hour, 23)
        XCTAssertEqual(t?.minute, 59)
        XCTAssertEqual(t?.second, 59)
    }

    func testTimeSerialize() {
        XCTAssertEqual(ICalTime(hour: 9, minute: 5, second: 3).description, "090503")
    }

    func testTimeInvalid() {
        XCTAssertNil(ICalTime.parse("240000")) // hour 24
        XCTAssertNil(ICalTime.parse("006000")) // minute 60
        XCTAssertNil(ICalTime.parse("000061")) // second 61
        XCTAssertEqual(ICalTime.parse("235960")?.second, 60) // a leap second (RFC 5545 section 3.3.12)
        XCTAssertNil(ICalTime.parse("12345"))  // too short
    }

    // MARK: DATE-TIME

    func testDateTimeParseFloating() {
        let dt = ICalDateTime.parse("20260115T103000")
        XCTAssertEqual(dt?.date.year, 2026)
        XCTAssertEqual(dt?.time.hour, 10)
        XCTAssertEqual(dt?.kind, .floating)
    }

    func testDateTimeParseUTC() {
        let dt = ICalDateTime.parse("20260115T103000Z")
        XCTAssertEqual(dt?.kind, .utc)
    }

    func testDateTimeSerialize() {
        let dt = ICalDateTime(
            date: ICalDate(year: 2026, month: 1, day: 15),
            time: ICalTime(hour: 10, minute: 30, second: 0),
            kind: .utc
        )
        XCTAssertEqual(dt.description, "20260115T103000Z")
    }

    func testDateTimeInvalid() {
        XCTAssertNil(ICalDateTime.parse("20260115103000"))  // missing T
        XCTAssertNil(ICalDateTime.parse("20260115T103000x")) // bad suffix
        XCTAssertNil(ICalDateTime.parse("20261315T103000"))  // bad month
    }

    // MARK: DURATION

    func testDurationParse() {
        let d = ICalDuration.parse("P1Y2M3DT4H5M6S")
        XCTAssertEqual(d?.years, 1)
        XCTAssertEqual(d?.months, 2)
        XCTAssertEqual(d?.weeks, 0)
        XCTAssertEqual(d?.days, 3)
        XCTAssertEqual(d?.hours, 4)
        XCTAssertEqual(d?.minutes, 5)
        XCTAssertEqual(d?.seconds, 6)
    }

    func testDurationParseNegative() {
        let d = ICalDuration.parse("-PT5M")
        XCTAssertEqual(d?.isNegative, true)
        XCTAssertEqual(d?.minutes, 5)
    }

    func testDurationParseWeeks() {
        XCTAssertEqual(ICalDuration.parse("P2W")?.weeks, 2)
    }

    func testDurationSerialize() {
        let d = ICalDuration(years: 1, days: 2, hours: 3)
        XCTAssertEqual(d.description, "P1Y2DT3H")
    }

    func testDurationSerializeNegative() {
        let d = ICalDuration(isNegative: true, minutes: 5)
        XCTAssertEqual(d.description, "-PT5M")
    }

    func testDurationInvalid() {
        XCTAssertNil(ICalDuration.parse("1P1D"))     // no P
        XCTAssertNil(ICalDuration.parse("P"))        // no components
        XCTAssertNil(ICalDuration.parse("PT1D"))     // D in time part
        XCTAssertNil(ICalDuration.parse("P1DT1X"))   // bad unit
        XCTAssertNil(ICalDuration.parse("P1D5"))     // dangling number
    }

    // MARK: UTC-OFFSET

    func testUTCOffsetParse() {
        XCTAssertEqual(ICalUTCOffset.parse("+0530")?.seconds, 5 * 3600 + 30 * 60)
        XCTAssertEqual(ICalUTCOffset.parse("-0800")?.seconds, -(8 * 3600))
        XCTAssertEqual(ICalUTCOffset.parse("+053030")?.seconds, 5 * 3600 + 30 * 60 + 30)
    }

    func testUTCOffsetSerialize() {
        XCTAssertEqual(ICalUTCOffset(seconds: 5 * 3600 + 30 * 60).description, "+0530")
        XCTAssertEqual(ICalUTCOffset(seconds: -(8 * 3600)).description, "-0800")
    }

    func testUTCOffsetInvalid() {
        XCTAssertNil(ICalUTCOffset.parse("0530"))    // no sign
        XCTAssertNil(ICalUTCOffset.parse("+2400"))   // hour 24
        XCTAssertNil(ICalUTCOffset.parse("+0560"))   // minute 60
        XCTAssertNil(ICalUTCOffset.parse("+05"))     // too short
    }

    // MARK: PERIOD

    func testPeriodParseDateTimeDuration() {
        let p = ICalPeriod.parse("20260115T103000Z/PT1H")
        guard case .dateTime(let dt)? = p?.start else { return XCTFail() }
        XCTAssertEqual(dt.kind, .utc)
        guard case .duration(let d)? = p?.end else { return XCTFail() }
        XCTAssertEqual(d.hours, 1)
    }

    /// RFC 5545 section 3.3.9: a period begins with a date-time.
    func testPeriodCannotBeginWithADuration() {
        XCTAssertNil(ICalPeriod.parse("PT1H/20260115T103000Z"))
    }

    func testPeriodSerialize() {
        let p = ICalPeriod(
            start: ICalDateTime.parse("20260115T103000Z")!,
            duration: ICalDuration(hours: 1)
        )
        XCTAssertEqual(p.description, "20260115T103000Z/PT1H")
    }

    func testPeriodInvalid() {
        XCTAssertNil(ICalPeriod.parse("20260115T103000Z"))  // no slash
        XCTAssertNil(ICalPeriod.parse("garbage/PT1H"))      // bad start
    }

    // MARK: BOOLEAN

    func testBoolean() {
        XCTAssertEqual(ICalValue.Boolean.parse("TRUE")?.value, true)
        XCTAssertEqual(ICalValue.Boolean.parse("false")?.value, false)
        XCTAssertNil(ICalValue.Boolean.parse("maybe"))
        XCTAssertEqual(ICalValue.Boolean(true).description, "TRUE")
        XCTAssertEqual(ICalValue.Boolean(false).description, "FALSE")
    }

    // MARK: INTEGER

    func testInteger() {
        XCTAssertEqual(ICalValue.Integer.parse("42")?.value, 42)
        XCTAssertEqual(ICalValue.Integer.parse("-7")?.value, -7)
        XCTAssertNil(ICalValue.Integer.parse("1.5"))
        XCTAssertNil(ICalValue.Integer.parse("abc"))
        XCTAssertEqual(ICalValue.Integer(42).description, "42")
    }

    // MARK: FLOAT

    func testFloat() {
        XCTAssertEqual(ICalValue.Float.parse("3.14")?.value, 3.14)
        XCTAssertEqual(ICalValue.Float.parse("-2")?.value, -2.0)
        XCTAssertNil(ICalValue.Float.parse("abc"))
        XCTAssertEqual(ICalValue.Float(3.14).description, "3.14")
    }

    // MARK: TEXT

    func testText() {
        XCTAssertEqual(ICalValue.Text.parse("hello").value, "hello")
        XCTAssertEqual(ICalValue.Text("hello").description, "hello")
    }

    // MARK: URI

    func testURI() {
        XCTAssertEqual(ICalValue.URI.parse("http://example.com").value, "http://example.com")
        XCTAssertEqual(ICalValue.URI("http://example.com").description, "http://example.com")
    }

    // MARK: BINARY

    func testBinary() {
        let data = Data([0x00, 0x01, 0x02])
        let b = ICalValue.Binary.parse(data.base64EncodedString())
        XCTAssertEqual(b?.data, data)
        XCTAssertEqual(ICalValue.Binary(data).description, data.base64EncodedString())
        XCTAssertNil(ICalValue.Binary.parse("not base64!!!"))
    }

    // MARK: CAL-ADDRESS

    func testCalAddress() {
        XCTAssertEqual(
            ICalValue.CalAddress.parse("mailto:alice@example.com").value,
            "mailto:alice@example.com"
        )
    }

    // MARK: RECUR

    func testRecurParse() {
        let r = Recur.parse("FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,FR")
        XCTAssertEqual(r?.freq, .weekly)
        XCTAssertEqual(r?.parts.count, 3)
        XCTAssertEqual(r?.parts[1].values, ["2"])
        XCTAssertEqual(r?.parts[2].values, ["MO", "FR"])
    }

    func testRecurSerialize() {
        let r = Recur.parse("FREQ=DAILY;COUNT=5")
        XCTAssertEqual(r?.description, "FREQ=DAILY;COUNT=5")
    }

    func testRecurInvalid() {
        XCTAssertNil(Recur.parse("INTERVAL=2"))       // no FREQ
        XCTAssertNil(Recur.parse("FREQ=HOURLYLY"))    // bad FREQ
        XCTAssertNil(Recur.parse("FREQ=DAILYCOUNT=5")) // missing =
    }

    func testRecurAllFreqs() {
        for f in Recur.Freq.allCases {
            XCTAssertNotNil(Recur.parse("FREQ=\(f.rawValue)"))
        }
    }
}
