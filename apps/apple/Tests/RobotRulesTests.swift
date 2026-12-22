import XCTest

/// A robot without a `modes` grid: the same rules as `cleaning.ts`.
final class RobotRulesTests: XCTestCase {
    func testTheLevelsAreTheRobotsFanSpeedsWithoutOff() {
        XCTAssertEqual(RobotRules.levels(["quiet", "max_plus", "off", "smart_mode"]), ["quiet", "max_plus", "smart_mode"])
        XCTAssertEqual(RobotRules.levels([]), [])
    }

    func testALabelComesFromTheSettingsThenFromTheAppThenTheRobot() {
        XCTAssertEqual(RobotRules.levelLabel("quiet", ["quiet": "Doux"]), "Doux")
        XCTAssertEqual(RobotRules.levelLabel("quiet", [:]), "Silencieux")
        XCTAssertEqual(RobotRules.levelLabel("Max+", [:]), "Max+")
        XCTAssertEqual(RobotRules.levelLabel("Smart Mode", [:]), "Intelligent")
        XCTAssertEqual(RobotRules.levelLabel("Deep", [:]), "Deep")
    }

    func testAReadingKeepsItsUnitAndSaysNothingWhenUnknown() {
        XCTAssertEqual(RobotRules.reading("76.6", unit: "m²"), "76.6 m²")
        XCTAssertEqual(RobotRules.reading("Salon", unit: nil), "Salon")
        XCTAssertNil(RobotRules.reading("unknown", unit: "%"))
        XCTAssertNil(RobotRules.reading("none", unit: nil))
        XCTAssertNil(RobotRules.reading(nil, unit: nil))
    }
}
