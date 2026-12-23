import XCTest

/// Les mêmes règles que `packages/core/src/domain/machine.test.ts`.
final class HeatingRulesTests: XCTestCase {
    private func e(_ id: String, _ state: String, _ attributes: [String: Any] = [:]) -> HAEntity {
        HAEntity(id: id, state: state, attributes: attributes)
    }
    private func pump(_ state: String) -> MachineState {
        MachineState(mode: state, options: ["stop", "heating", "cooling"], available: state != "unavailable", stop: "stop", cooling: "cooling")
    }

    func testModesAndPower() {
        XCTAssertEqual(pump("heating").modes, ["heating", "cooling"])
        XCTAssertTrue(pump("stop").off)
        XCTAssertTrue(pump("cooling").cooling)
        XCTAssertEqual(pump("cooling").powerOption(last: "cooling"), "stop")
        XCTAssertEqual(pump("stop").powerOption(last: "cooling"), "cooling")
        XCTAssertEqual(pump("stop").powerOption(last: "gone"), "heating")
        XCTAssertNil(pump("unavailable").powerOption(last: nil))
    }

    func testFaultOnlyWhenThereIsOne() {
        for none in ["0", "none", "OK", "No error", "unknown", "unavailable", ""] {
            XCTAssertNil(HeatingRules.fault(e("sensor.e", none)), none)
        }
        XCTAssertEqual(HeatingRules.fault(e("sensor.e", "12")), "12")
    }

    func testNumberSetting() {
        let n = NumberSetting(e("number.comfort", "20.0", ["min": 19, "max": 20.5, "step": 0.5]))
        XCTAssertEqual(n.stepped(1), 20.5)
        XCTAssertNil(n.stepped(1, from: 20.5))
    }

    func testDates() {
        XCTAssertEqual(HeatingRules.date(e("input_datetime.from", "2026-12-23 18:00:00")).map(HeatingRules.local), "2026-12-23 18:00:00")
        XCTAssertNil(HeatingRules.date(e("datetime.to", "unknown")))
    }

    func testReadings() {
        XCTAssertEqual(HeatingRules.reading(e("sensor.c", "1.081", ["unit_of_measurement": "EUR"])), "1,08 €")
        XCTAssertEqual(HeatingRules.reading(e("sensor.k", "5", ["unit_of_measurement": "kWh"])), "5 kWh")
        XCTAssertEqual(HeatingRules.reading(e("sensor.t", "20", ["unit_of_measurement": "°C"])), "20,0 °C")
    }

    func testAThermostatThatSaysNothingIsHeatingBelowItsSetpoint() {
        XCTAssertTrue(HeatingRules.isHeating(mode: "heat", action: nil, current: 19.9, target: 20))
        XCTAssertFalse(HeatingRules.isHeating(mode: "heat", action: nil, current: 20, target: 20))
        XCTAssertFalse(HeatingRules.isHeating(mode: "heat", action: "idle", current: 18, target: 20))
        XCTAssertFalse(HeatingRules.isHeating(mode: "off", action: nil, current: 18, target: 20))
        XCTAssertFalse(HeatingRules.isHeating(mode: "cool", action: nil, current: 18, target: 20))
        XCTAssertFalse(HeatingRules.isHeating(mode: "heat", action: nil, current: nil, target: 20))
    }

    func testTheHomeTileOffersTheThermostatModesAndOneNotice() {
        XCTAssertEqual(HeatingRules.thermostatModes(["off", "cool", "fan_only"]), ["cool", "off"])
        XCTAssertEqual(HeatingRules.thermostatModes([]), ["heat", "off", "auto"])
        XCTAssertEqual(HeatingRules.homeNotice(absent: true, forced: true), .absence)
        XCTAssertEqual(HeatingRules.homeNotice(absent: false, forced: true), .override)
        XCTAssertNil(HeatingRules.homeNotice(absent: false, forced: false))
    }
}
