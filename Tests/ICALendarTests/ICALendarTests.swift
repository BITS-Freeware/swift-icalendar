import XCTest
@testable import ICALendar

final class ICALendarTests: XCTestCase {
    func testVersion() {
        XCTAssertEqual(ICALendar.version, "0.1.0")
    }
}
