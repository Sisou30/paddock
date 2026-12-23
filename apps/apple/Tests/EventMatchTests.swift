import XCTest

/// Which recorded event a notification speaks of.
final class EventMatchTests: XCTestCase {
    private let at = Date(timeIntervalSince1970: 1_000_000)

    func testAFolderIsItsCameraWhateverTheSpelling() {
        XCTAssertEqual(EventMatch.sameCamera(folder: "Terrasse_arrière", names: ["Terrasse arrière"]), true)
        XCTAssertEqual(EventMatch.sameCamera(folder: "Porte_d_entrée", names: ["Porte d'entrée"]), true)
        XCTAssertEqual(EventMatch.sameCamera(folder: "Cuisine", names: ["Kitchen", "Cuisine"]), true)
        XCTAssertEqual(EventMatch.sameCamera(folder: "Terrasse", names: ["Terrasse arrière"]), false)
    }

    func testTheEventClosestToTheNotificationIsTaken() {
        let dates = [at.addingTimeInterval(-600), at.addingTimeInterval(-40), at.addingTimeInterval(-5)]
        XCTAssertEqual(EventMatch.nearest(dates, to: at), 2)
    }

    func testAnEventTooFarBeforeOrAfterIsNotTheOne() {
        XCTAssertNil(EventMatch.nearest([at.addingTimeInterval(-120)], to: at))
        XCTAssertNil(EventMatch.nearest([at.addingTimeInterval(200)], to: at))
        XCTAssertEqual(EventMatch.nearest([at.addingTimeInterval(100)], to: at), 0)
    }
}
