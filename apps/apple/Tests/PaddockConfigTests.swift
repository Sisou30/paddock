import XCTest

/// The Swift model of paddock.yaml against the example configuration of the repository
/// (Fixtures/paddock.example.json, written by `pnpm config:export --example`).
final class PaddockConfigTests: XCTestCase {
    func testAGateKeepsItsPedestrianCommand() throws {
        let gate = try JSONDecoder().decode(PaddockConfig.GateEntry.self, from: Data(#"{"name":"Gate","type":"portail","command":"cover.gate","pedestrian":"script.walk","alertAfterMinutes":2}"#.utf8))
        XCTAssertEqual(gate.pedestrian, "script.walk")
    }

    private func fixture() throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "paddock.example", withExtension: "json"))
        return try Data(contentsOf: url)
    }

    func testTheExampleIsRead() throws {
        let config = try PaddockConfig.decode(try fixture())
        XCTAssertEqual(config.locale, "en")
        XCTAssertEqual(config.home.gates?.first?.command, "cover.garage_door")
        XCTAssertEqual(config.home.gates?.last?.sensor, "binary_sensor.gate_contact")
        XCTAssertEqual(config.home.cinema?.projector?.on, "script.projector_on")
        XCTAssertEqual(config.covers.count, 3)
        XCTAssertEqual(config.covers.first { $0.window == true }?.id, "skylight")
        XCTAssertEqual(config.lighting.lights.map(\.id), ["living", "tv", "desk", "shelf", "pantry"])
        XCTAssertEqual(config.lighting.rows.map(\.type), ["room", "room", "scenes", "room"])
        XCTAssertEqual(config.heating?.zones.count, 4)
        XCTAssertEqual(config.heating?.zones[1].fanModes?["low"], "Low")
        XCTAssertEqual(config.cleaning?.robots.first?.modes?.options?["both"]?["deep"], "Vacuum And Mop Deep")
        XCTAssertEqual(config.cameras?.doorbell?.camera, "camera.front_door")
        XCTAssertEqual(config.energy?.rate?.colours.map(\.tone), ["blue", "white", "red"])
        XCTAssertFalse(config.energy?.consumers.isEmpty ?? true)
        XCTAssertEqual(config.outdoor?.poolDevice?.mode, "input_select.pool_pump_mode")
        XCTAssertEqual(config.people.map(\.name), ["Alex", "Sam"])
        XCTAssertEqual(config.automations?.sensors.first?.on, "Open")
    }

    /// Every setting of the example has a place in the model: what the model keeps, written again, is the example.
    /// A setting added to schema.ts and to the example but not to PaddockConfig.swift fails here.
    func testNoSettingOfTheExampleIsLost() throws {
        let data = try fixture()
        let example = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let known = Self.paths(of: Mirror(reflecting: try PaddockConfig.decode(data)))
        let missing = Self.paths(of: example).subtracting(known).sorted()
        XCTAssertEqual(missing, [], "settings of the example that PaddockConfig.swift does not read")
    }

    /// Paths of a JSON value, lists flattened and keys of free dictionaries (labels, options) left out: "home.gate.entity".
    private static func paths(of value: Any, _ prefix: String = "") -> Set<String> {
        if let object = value as? [String: Any] {
            if freeKeys.contains(prefix) { return [prefix] }
            return object.reduce(into: []) { $0.formUnion(paths(of: $1.value, prefix.isEmpty ? $1.key : prefix + "." + $1.key)) }
        }
        if let list = value as? [Any] { return list.reduce(into: prefix.isEmpty ? [] : [prefix]) { $0.formUnion(paths(of: $1, prefix)) } }
        return [prefix]
    }
    /// Dictionaries whose keys are the person's own words.
    private static let freeKeys: Set<String> = ["heating.zones.fanModes", "heating.mode.labels", "heating.machine.labels", "cleaning.robots.modes.options", "cleaning.robots.modeLabels", "outdoor.poolDevice.labels"]

    /// The same paths, from what the model holds (nil left out).
    private static func paths(of mirror: Mirror, _ prefix: String = "") -> Set<String> {
        var found: Set<String> = []
        for child in mirror.children {
            guard var label = child.label else { continue }
            if label.hasPrefix("_") { label.removeFirst() }   // property wrappers
            let path = prefix.isEmpty ? label : prefix + "." + label
            found.formUnion(paths(ofValue: child.value, path))
        }
        return found
    }
    private static func paths(ofValue value: Any, _ path: String) -> Set<String> {
        let mirror = Mirror(reflecting: value)
        switch mirror.displayStyle {
        case .optional: return mirror.children.first.map { paths(ofValue: $0.value, path) } ?? []
        case .collection: return mirror.children.reduce(into: [path]) { $0.formUnion(paths(ofValue: $1.value, path)) }
        case .dictionary: return [path]
        case .struct:
            // @OrEmpty: look through the wrapper
            if let wrapped = mirror.children.first(where: { $0.label == "wrappedValue" }) { return paths(ofValue: wrapped.value, path) }
            return paths(of: mirror, path)
        default: return [path]
        }
    }
}
