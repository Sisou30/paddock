import XCTest

/// The half hours of the Energy day chart, up to the last measure received.
final class DayCurveTests: XCTestCase {
    func testAFinishedHalfHourSpansThirtyMinutesAndSitsInItsMiddle() {
        XCTAssertEqual(DayCurve.points(upTo: 3600), [DayCurve.Point(slot: 0, hours: 0.5, at: 900), DayCurve.Point(slot: 1, hours: 0.5, at: 2700)])
    }

    func testTheRunningHalfHourIsMeasuredOverWhatIsKnownAndEndsThere() {
        XCTAssertEqual(DayCurve.points(upTo: 2400).last, DayCurve.Point(slot: 1, hours: 600.0 / 3600, at: 2400))
        // 0.2 kWh in ten minutes is 1.2 kW, not 0.4
        XCTAssertEqual((0.2 / DayCurve.points(upTo: 2400)[1].hours * 10).rounded(), 12)
    }

    func testNothingBeforeTheFirstMeasureAndNothingAfterMidnight() {
        XCTAssertEqual(DayCurve.points(upTo: 0), [])
        XCTAssertEqual(DayCurve.points(upTo: 90_000).count, 48)
    }
}
