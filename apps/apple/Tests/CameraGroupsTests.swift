import XCTest

/// One filter per group of cameras, same rules as the tablet.
final class CameraGroupsTests: XCTestCase {
    func testTheGroupsAreNamedOnceInTheOrderOfTheList() {
        XCTAssertEqual(CameraGroups.names(["Home", "", "Cabin", "Home"]), ["Home", "Cabin"])
        XCTAssertEqual(CameraGroups.names(["", ""]), [])
    }

    func testTheScreenOpensOnTheDefaultGroup() {
        XCTAssertEqual(CameraGroups.shown(["Home", "Cabin"], picked: nil, fallback: "Cabin"), "Cabin")
        XCTAssertEqual(CameraGroups.shown(["Home", "Cabin"], picked: nil, fallback: ""), "")
        XCTAssertEqual(CameraGroups.shown(["Home", "Cabin"], picked: nil, fallback: "Office"), "")
    }

    func testWhatWasTouchedIsKeptEveryCameraIncluded() {
        XCTAssertEqual(CameraGroups.shown(["Home", "Cabin"], picked: "Home", fallback: "Cabin"), "Home")
        XCTAssertEqual(CameraGroups.shown(["Home", "Cabin"], picked: "", fallback: "Cabin"), "")
    }
}
