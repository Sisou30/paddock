import XCTest

/// The address a person types or pastes, before the app signs in with it.
final class HALoginTests: XCTestCase {
    func testAnAddressKeepsOnlySchemeHostAndPort() {
        XCTAssertEqual(HALogin.clean("192.168.1.20:8123"), "http://192.168.1.20:8123")
        XCTAssertEqual(HALogin.clean("  http://homeassistant.local:8123/lovelace/0?edit=1 "), "http://homeassistant.local:8123")
        XCTAssertEqual(HALogin.clean("HTTPS://ha.example.com/"), "https://ha.example.com")
        XCTAssertNil(HALogin.clean(""))
    }

    func testTheHomeNetworkIsRecognised() throws {
        XCTAssertTrue(try HALogin("http://192.168.1.20:8123").isLocal)
        XCTAssertTrue(try HALogin("192.168.1.10").isLocal)
        XCTAssertTrue(try HALogin("homeassistant.local:8123").isLocal)
        XCTAssertTrue(try HALogin("http://homeassistant:8123").isLocal)
        XCTAssertFalse(try HALogin("https://ha.example.com").isLocal)
        XCTAssertFalse(try HALogin("http://172.40.0.1").isLocal)
    }

    func testAFailureSaysWhatToDo() throws {
        let home = try HALogin("192.168.1.20:8123")
        XCTAssertTrue(home.explain(URLError(.notConnectedToInternet)).contains("Réseau local"))
        XCTAssertTrue(home.explain(URLError(.timedOut)).contains("192.168.1.20:8123"))
        // a .local name only exists on the home Wi-Fi: outside, an external address is needed
        XCTAssertTrue(try HALogin("homeassistant.local:8123").explain(URLError(.cannotFindHost)).contains("Wi-Fi de la maison"))
        XCTAssertTrue(try HALogin("ha.example.org:8123").explain(URLError(.cannotFindHost)).contains("adresse IP"))
    }
}
