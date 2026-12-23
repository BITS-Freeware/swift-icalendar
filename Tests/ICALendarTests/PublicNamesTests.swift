import Foundation
import ICALendar
import XCTest

final class PublicNamesTests: XCTestCase {
    /// This module must not clash with Foundation's `Calendar`.
    func testFoundationCalendarStaysVisible() {
        XCTAssertEqual(Calendar(identifier: .gregorian).identifier, .gregorian)
    }

    @available(*, deprecated, message: "Tests the old names.")
    func testOldNamesAreAliases() {
        XCTAssert(Component.self == ICalComponent.self)
        XCTAssert(Property.self == ICalProperty.self)
        XCTAssert(ValidationIssue.self == ICalValidationIssue.self)
    }
}
