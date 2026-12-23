import XCTest

/// What the widgets of the example home can show and send.
final class WidgetItemTests: XCTestCase {
    @MainActor
    override func setUp() async throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "paddock.example", withExtension: "json"))
        HomeConfig.apply(try PaddockConfig.decode(try Data(contentsOf: url)))
    }

    private func item(_ id: String) throws -> WidgetItem { try XCTUnwrap(WidgetItem.all.first { $0.id == id }) }

    func testTheListNamesWhatTheHomeHas() {
        let ids = WidgetItem.all.map(\.id)
        XCTAssertTrue(ids.contains("device:switch.pool_pump"))
        XCTAssertEqual(ids.filter { $0.hasPrefix("light:") }.count, HomeConfig.lights.count)
        XCTAssertEqual(Set(ids).count, ids.count)
    }

    func testAPressOnALampOrARelayUsesTheGenericService() throws {
        let lamp = try XCTUnwrap(WidgetItem.all.first { $0.id.hasPrefix("light:") })
        XCTAssertEqual(lamp.calls(state: nil).map(\.domain), ["homeassistant"])
        XCTAssertEqual(try item("allOff").calls(state: nil).first?.entities, HomeConfig.lights.map(\.entity))
    }

    func testAShutterClosesWhenOpen() throws {
        let cover = try XCTUnwrap(WidgetItem.all.first { $0.id.hasPrefix("cover:") })
        let entity = try XCTUnwrap(cover.stateEntity)
        XCTAssertEqual(cover.calls(state: HAEntity(id: entity, state: "open")).first?.service, "close_cover")
        XCTAssertEqual(cover.calls(state: HAEntity(id: entity, state: "closed")).first?.service, "open_cover")
    }

    func testTheAlarmIsShownAndNeverCommanded() throws {
        let alarm = try item("alarm")
        XCTAssertEqual(alarm.stateEntity, "paddock.alarm")
        for state in ["disarmed", "armed", "triggered"] { XCTAssertEqual(alarm.calls(state: HAEntity(id: "paddock.alarm", state: state)), []) }
        XCTAssertFalse(alarm.isActive(HAEntity(id: "paddock.alarm", state: "disarmed")))
        XCTAssertEqual(alarm.status(HAEntity(id: "paddock.alarm", state: "armed")), "Armée")
        XCTAssertEqual(alarm.status(nil), "—")
    }

    func testOnlyWhatDisarmsAsksForTheIPhoneToBeUnlocked() {
        XCTAssertEqual(WidgetItem.all.filter(\.needsUnlock).map(\.id), HomeConfig.securityAll.isEmpty ? [] : ["surveillance", "atHome"])
    }

    func testAPlaceLeftAloneTakesAPreferredButtonAndNeverTwice() {
        let slots = WidgetItem.slots(chosen: [nil, "allOff", nil, "device:gone"], preferred: ["gate:", "allOff", "coversClose"])
        let ids = slots.compactMap { $0?.id }
        XCTAssertEqual(ids.count, 4)
        XCTAssertEqual(Set(ids).count, 4)
        XCTAssertTrue(ids[0].hasPrefix("gate:"))
        XCTAssertEqual(ids[1], "allOff")
        XCTAssertEqual(ids[2], "coversClose")
    }
}
