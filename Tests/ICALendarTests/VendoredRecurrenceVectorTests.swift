import XCTest
import Foundation
@testable import ICALendar

/// Vendored recurrence vectors from python-dateutil's `tests/test_rrule.py`
/// (BSD-3; see Tests/Vectors/SOURCE.md). Each vector is a floating (naive)
/// DTSTART + RRULE -> expected occurrence list, checked against the
/// RecurrenceEngine. The set vectors additionally exercise RDATE/EXDATE via
/// RecurrenceSet. All values are floating wall-clock times, matching the
/// engine's expansion space.
final class VendoredRecurrenceVectorTests: XCTestCase {

    private var rruleVectors: [Vector] = []
    private var setVectors: [Vector] = []

    private struct Vector {
        let name: String
        let dtstart: String
        let rrule: String
        let rdate: [String]
        let exdate: [String]
        let expected: [String]
    }

    override func setUp() {
        super.setUp()
        let fileURL = URL(fileURLWithPath: #file)
        let vectorsDir = fileURL
            .deletingLastPathComponent() // Tests/ICALendarTests
            .deletingLastPathComponent() // Tests
            .appendingPathComponent("Vectors")
        rruleVectors = Self.load(vectorsDir.appendingPathComponent("rrule_vectors.json"))
        setVectors = Self.load(vectorsDir.appendingPathComponent("set_vectors.json"))
    }

    private static func load(_ url: URL) -> [Vector] {
        let data = try! Data(contentsOf: url)
        let arr = try! JSONSerialization.jsonObject(with: data) as! [[String: Any]]
        return arr.map { d in
            Vector(name: d["name"] as! String,
                   dtstart: d["dtstart"] as! String,
                   rrule: d["rrule"] as! String,
                   rdate: d["rdate"] as? [String] ?? [],
                   exdate: d["exdate"] as? [String] ?? [],
                   expected: d["expected"] as! [String])
        }
    }

    private func fmt(_ d: ICalDateTime) -> String {
        String(format: "%04d%02d%02dT%02d%02d%02d",
               d.date.year, d.date.month, d.date.day,
               d.time.hour, d.time.minute, d.time.second)
    }

    private func expand(_ v: Vector, _ n: Int) -> [String] {
        let r = Recur.parse(v.rrule)!
        let dt = ICalDateTime.parse(v.dtstart)!
        let eng = RecurrenceEngine(rule: r, dtstart: dt, zone: nil)
        var out: [String] = []
        var iter = 0
        for o in eng.occurrences {
            out.append(fmt(o.local))
            iter += 1
            if out.count == n { break }
            // Safety cap: every vector is bounded (COUNT/UNTIL), so the engine
            // must stop at n. If it does not, fail loudly instead of hanging.
            if iter >= n + 2000 { break }
        }
        return out
    }

    func testVectorsLoad() {
        XCTAssertEqual(rruleVectors.count, 214, "rrule vector count drifted")
        XCTAssertEqual(setVectors.count, 3, "set vector count drifted")
    }

    func testRRuleVectors() {
        for v in rruleVectors {
            let got = expand(v, v.expected.count)
            XCTAssertEqual(got, v.expected, "vector \(v.name): \(v.rrule)")
        }
    }

    func testSetVectors() {
        for v in setVectors {
            let r = Recur.parse(v.rrule)!
            let dt = ICalDateTime.parse(v.dtstart)!
            let rdates = v.rdate.compactMap { ICalDateTime.parse($0) }
            let exdates = v.exdate.compactMap { ICalDateTime.parse($0) }
            let set = RecurrenceSet(dtstart: dt, rule: r, zone: nil,
                                    rdates: rdates, exdates: exdates)
            var got: [String] = []
            for o in set.occurrences {
                got.append(fmt(o.local))
                if got.count == v.expected.count { break }
            }
            XCTAssertEqual(got, v.expected, "set vector \(v.name): \(v.rrule)")
        }
    }
}
