import XCTest

/// What the apps make of the example settings (HomeConfig.apply).
final class HomeConfigTests: XCTestCase {
    @MainActor
    override func setUp() async throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "paddock.example", withExtension: "json"))
        HomeConfig.apply(try PaddockConfig.decode(try Data(contentsOf: url)))
    }

    func testLightsKeepTheOrderOfTheRows() {
        XCTAssertEqual(HomeConfig.lightRooms, ["Living room", "Office", "Other"])
        XCTAssertEqual(HomeConfig.lights.count, 5)
        XCTAssertEqual(HomeConfig.lights.first { $0.id == "desk" }?.icon, "lamp.desk.fill")
    }

    func testARoofWindowStaysOutOfOpenAndCloseAll() {
        XCTAssertEqual(HomeConfig.coverGroups.map(\.name), ["Living room", "Bedroom"])
        XCTAssertEqual(HomeConfig.coverGroups[0].covers.map(\.id), ["living", "skylight"])
        XCTAssertEqual(HomeConfig.allCovers.map(\.id), ["living", "bedroom"])
    }

    func testACameraKeepsItsButtons() {
        XCTAssertEqual(HomeConfig.cameras.first { $0.id == "camera.garden" }?.actions.map(\.entity), ["cover.garden_gate", "light.garden"])
        XCTAssertEqual(HomeConfig.cameras.first { $0.id == "camera.front_door" }?.actions.count, 0)
    }

    func testACameraGateOpensWhenClosedAndWaitsWhileMoving() {
        XCTAssertEqual(HomeConfig.CameraButton.press("cover.gate", state: "closed")?.service, "open_cover")
        XCTAssertEqual(HomeConfig.CameraButton.press("cover.gate", state: "open")?.service, "close_cover")
        XCTAssertNil(HomeConfig.CameraButton.press("cover.gate", state: "closing"))
        XCTAssertEqual(HomeConfig.CameraButton.press("light.yard", state: "on")?.service, "turn_off")
    }

    func testOutdoorDevicesComeFromTheSettings() {
        XCTAssertEqual(HomeConfig.poolDevice?.entity, "switch.pool_pump")
        XCTAssertEqual(HomeConfig.poolDevice?.on, "Filtering")
        XCTAssertEqual(HomeConfig.outdoorDevices.map(\.name), ["Garden lights"])
        XCTAssertEqual(HomeConfig.outdoorDevices.first?.icon, "tree.fill")
    }

    func testTheRestOfTheHome() {
        XCTAssertEqual(HomeConfig.gate, "cover.garage_door")
        XCTAssertEqual(HomeConfig.indoor.map(\.label), ["House", "Office"])
        XCTAssertEqual(HomeConfig.tempPool, "sensor.pool_temperature")
        XCTAssertEqual(HomeConfig.vacuumHouse, "vacuum.robot")
        // the example's second robot has no rooms and no grid: it is driven simply (start, pause, dock)
        XCTAssertEqual(HomeConfig.vacuum, "vacuum.upstairs_robot")
        XCTAssertEqual(HomeConfig.vacuumOptions["both"]?["normal"], "Vacuum And Mop")
        XCTAssertEqual(HomeConfig.vacuumDefault.kind, "both")
        XCTAssertEqual(HomeConfig.cameras.map(\.id), ["camera.front_door", "camera.garden"])
        XCTAssertEqual(HomeConfig.doorbellCamera, "camera.front_door")
        XCTAssertEqual(HomeConfig.speakers.map(\.symbol), ["hifispeaker.fill", "homepodmini.fill"])
        XCTAssertEqual(HomeConfig.PS5.console, "media_player.playstation_5")
        XCTAssertEqual(HomeConfig.appleTVs.first?.media, "media_player.apple_tv")
        XCTAssertEqual(HomeConfig.people.map(\.name), ["Alex", "Sam"])
    }

    @MainActor
    func testAHomeWithOneRobotHasNoSecondCard() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "paddock.example", withExtension: "json"))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var cleaning = try XCTUnwrap(json["cleaning"] as? [String: Any])
        cleaning["robots"] = [["entity": "vacuum.only", "name": "Only"]]
        json["cleaning"] = cleaning
        HomeConfig.apply(try PaddockConfig.decode(try JSONSerialization.data(withJSONObject: json)))
        XCTAssertEqual(HomeConfig.vacuumHouse, "vacuum.only")
        XCTAssertEqual(HomeConfig.vacuumHouseName, "Only")
        XCTAssertEqual(HomeConfig.vacuum, "")
    }

    /// A setting of the wrong shape: the app says where it is in paddock.yaml, and keeps the home it had.
    @MainActor
    func testAWrongSettingSaysWhereItIs() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "paddock.example", withExtension: "json"))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var lighting = try XCTUnwrap(json["lighting"] as? [String: Any])
        lighting["lights"] = "light.living_room"
        json["lighting"] = lighting
        let data = try JSONSerialization.data(withJSONObject: json)
        XCTAssertThrowsError(try HomeConfig.take(json: data, keep: false)) { error in
            let text = error.localizedDescription
            XCTAssertTrue(text.hasPrefix("lighting.lights : "), text)
            XCTAssertTrue(text.contains("une liste"), text)
        }
        XCTAssertEqual(HomeConfig.lights.count, 5)
    }

    func testAGateHasItsOwnIcon() {
        XCTAssertEqual(Symbols.sf("gate", "bolt.fill"), "door.sliding.right.hand.closed")
        XCTAssertEqual(Symbols.sf("garage_door", "bolt.fill"), "door.garage.closed")
    }

    func testAnUnknownIconFallsBack() {
        XCTAssertEqual(Symbols.sf("not_an_icon", "power"), "power")
        XCTAssertEqual(Symbols.sf(nil, "power"), "power")
    }

    func testSettingsKeptSinceTheyWereReadAreReadAgain() {
        XCTAssertTrue(HomeConfig.isStale(loaded: false, unkept: false, applied: nil, kept: "a"))
        XCTAssertFalse(HomeConfig.isStale(loaded: true, unkept: false, applied: "a", kept: "a"))
        XCTAssertTrue(HomeConfig.isStale(loaded: true, unkept: false, applied: "a", kept: "b"))
        // the demo home is not replaced by the one kept on the device
        XCTAssertFalse(HomeConfig.isStale(loaded: true, unkept: true, applied: "a", kept: "a"))
    }
}
