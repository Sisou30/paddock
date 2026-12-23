import XCTest

final class OpeningRulesTests: XCTestCase {
    func testASilentSensorIsNeverClosed() {
        XCTAssertEqual(OpeningRules.state("on"), .open)
        XCTAssertEqual(OpeningRules.state("off"), .closed)
        XCTAssertEqual(OpeningRules.state("unavailable"), .unknown)
        XCTAssertEqual(OpeningRules.state(nil), .unknown)
    }

    func testEmptyOnlyWhenEveryoneIsKnownToBeAway() {
        XCTAssertTrue(OpeningRules.nobodyHome(["not_home", "Work"]))
        XCTAssertFalse(OpeningRules.nobodyHome(["not_home", "unavailable"]))
        XCTAssertFalse(OpeningRules.nobodyHome(["not_home", nil]))
        XCTAssertFalse(OpeningRules.nobodyHome([]))
    }
}
