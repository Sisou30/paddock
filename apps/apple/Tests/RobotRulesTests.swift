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

    func testTheStartButtonSaysWhatItWillDo() {
        XCTAssertEqual(RobotRules.startTitle(selected: 0, zone: nil, paused: false, hasRooms: true), "Nettoyer toute la maison")
        XCTAssertEqual(RobotRules.startTitle(selected: 0, zone: nil, paused: false, hasRooms: false), "Démarrer")
        XCTAssertEqual(RobotRules.startTitle(selected: 0, zone: nil, paused: true, hasRooms: true), "Reprendre")
        XCTAssertEqual(RobotRules.startTitle(selected: 3, zone: "Chambres", paused: false, hasRooms: true), "Nettoyer chambres")
        XCTAssertEqual(RobotRules.startTitle(selected: 1, zone: nil, paused: false, hasRooms: true), "Nettoyer 1 pièce")
        XCTAssertEqual(RobotRules.startTitle(selected: 2, zone: nil, paused: true, hasRooms: true), "Nettoyer 2 pièces")
    }

    func testARobotThatCannotPauseIsStopped() {
        XCTAssertEqual(RobotRules.canPause(supportedFeatures: 30524), true)
        XCTAssertEqual(RobotRules.canPause(supportedFeatures: 8), false)
        XCTAssertEqual(RobotRules.canPause(supportedFeatures: nil), false)
    }

    func testAReadingKeepsItsUnitAndSaysNothingWhenUnknown() {
        XCTAssertEqual(RobotRules.reading("76.6", unit: "m²"), "76.6 m²")
        XCTAssertEqual(RobotRules.reading("Salon", unit: nil), "Salon")
        XCTAssertNil(RobotRules.reading("unknown", unit: "%"))
        XCTAssertNil(RobotRules.reading("none", unit: nil))
        XCTAssertNil(RobotRules.reading(nil, unit: nil))
    }

    func testARobotWithNothingWrongReportsNoError() {
        for state in ["none", "no_error", "unknown", "unavailable", ""] { XCTAssertNil(RobotRules.error(state), state) }
        XCTAssertNil(RobotRules.error(nil))
        XCTAssertEqual(RobotRules.error("lidar_blocked"), "lidar_blocked")
    }
}
