import XCTest
@testable import ICALendar

final class ICALendarTests: XCTestCase {
    func testVersion() {
        XCTAssertEqual(ICALibrary.version, "0.1.0")
    }
}
