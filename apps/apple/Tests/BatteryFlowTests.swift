import XCTest

/// Which way the battery runs: the same rules as `energy.test.ts`.
final class BatteryFlowTests: XCTestCase {
    func testASensorSaysChargingOrDischargingAndAnythingElseIsIdle() {
        XCTAssertEqual(BatteryFlow.from(state: "charging"), .charging)
        XCTAssertEqual(BatteryFlow.from(state: "discharging"), .discharging)
        XCTAssertEqual(BatteryFlow.from(state: "idle"), .idle)
        XCTAssertEqual(BatteryFlow.from(state: "standby"), .idle)
    }

    func testAnEmptyOrUnknownStateGivesNoAnswer() {
        XCTAssertNil(BatteryFlow.from(state: nil))
        XCTAssertNil(BatteryFlow.from(state: ""))
        XCTAssertNil(BatteryFlow.from(state: "unknown"))
        XCTAssertNil(BatteryFlow.from(state: "unavailable"))
    }

    func testTheLevelWorksTheDirectionOutFromTwoReadings() {
        XCTAssertEqual(BatteryFlow.guess(previous: 4.0, current: 4.3), .charging)
        XCTAssertEqual(BatteryFlow.guess(previous: 4.3, current: 4.0), .discharging)
        // noise is not a flow, and one reading is not a direction
        XCTAssertEqual(BatteryFlow.guess(previous: 4.0, current: 4.01), .idle)
        XCTAssertEqual(BatteryFlow.guess(previous: nil, current: 4.0), .idle)
    }

    @MainActor
    func testTheExampleHomeNamesItsBatteryStateSensor() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "paddock.example", withExtension: "json"))
        HomeConfig.apply(try PaddockConfig.decode(try Data(contentsOf: url)))
        XCTAssertEqual(HomeConfig.batteryState, "sensor.battery_state")
    }

    /// The same as `batteryLevel` in energy.test.ts.
    func testAVirtualBatteryIsDrawnAgainstItsScale() {
        XCTAssertEqual(BatteryFlow.level(kwh: 5, capacity: 10, scale: nil), 50)
        XCTAssertEqual(BatteryFlow.level(kwh: 14, capacity: 10, scale: nil), 100)
        XCTAssertEqual(BatteryFlow.level(kwh: 5, capacity: nil, scale: 20), 25)
        XCTAssertEqual(BatteryFlow.level(kwh: 5, capacity: nil, scale: nil), 5)
        XCTAssertEqual(BatteryFlow.level(kwh: -1, capacity: nil, scale: 0), 0)
    }
}
