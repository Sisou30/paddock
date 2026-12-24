import Foundation

/// The shape of `paddock.yaml`, as the Paddock integration serves it (`paddock/config`).
/// Mirror of `packages/core/src/config/schema.ts`: a setting added there is added here, and
/// `Tests/PaddockConfigTests.swift` checks that the example configuration is read whole.
/// Unknown settings are ignored; a list the file leaves out is empty.
struct PaddockConfig: Decodable, Equatable {
    var locale: String
    var idleMinutes: Double?
    var homeAfterMinutes: Double?
    var multiHome: MultiHome?
    var navigation: Navigation?
    var automations: Automations?
    var home: Home
    @OrEmpty var covers: [Cover]
    var movies: Movies?
    var gaming: Gaming?
    var music: Music?
    var energy: Energy?
    var outdoor: Outdoor?
    var heating: Heating?
    var cleaning: Cleaning?
    var cameras: Cameras?
    var lighting: Lighting
    @OrEmpty var people: [Person]
    @OrEmpty var calendars: [Calendar]
    var sidebar: Sidebar

    /// A second home, with its own Home Assistant. Only the first of `others` is used.
    struct MultiHome: Decodable, Equatable {
        var name: String
        @OrEmpty var others: [Other]
        struct Other: Decodable, Equatable { var name: String; var url: String }
    }

    /// The menus: the tablet's bar (`main`, `more`), the phone's four tabs (`phone`), screens never shown (`hidden`).
    struct Navigation: Decodable, Equatable {
        @OrEmpty var main: [String]
        @OrEmpty var more: [String]
        @OrEmpty var hidden: [String]
        @OrEmpty var phone: [String]
    }

    struct Automations: Decodable, Equatable {
        var enabled: Bool?
        @OrEmpty var sensors: [Sensor]
        struct Sensor: Decodable, Equatable { var entity: String; var name: String; var icon: String?; var on: String?; var off: String? }
    }

    struct Home: Decodable, Equatable {
        var summary: String?
        var climate: Climate?
        var gate: Gate?
        var gates: [GateEntry]?
        var cinema: Cinema?
        var alerts: Alerts?
        @OrEmpty var openings: [Opening]
        struct Opening: Decodable, Equatable { var entity: String; var name: String }
        @OrEmpty var actions: [Action]
        /// A quick action of the Home page (`home.actions`): a plug, a scene… `code` (written as a number or a string)
        /// is asked first on the screens `codeOn` names (`tablet`, `phone`; both without it).
        struct Action: Decodable, Equatable {
            var entity: String; var name: String; var icon: String; var detail: String?; var code: String?; var codeOn: [String]?
            enum Keys: String, CodingKey { case entity, name, icon, detail, code, codeOn }
            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: Keys.self)
                entity = try c.decode(String.self, forKey: .entity); name = try c.decode(String.self, forKey: .name)
                icon = try c.decode(String.self, forKey: .icon); detail = try c.decodeIfPresent(String.self, forKey: .detail)
                code = (try? c.decodeIfPresent(String.self, forKey: .code)) ?? (try? c.decodeIfPresent(Int.self, forKey: .code)).flatMap { $0.map(String.init) }
                codeOn = try c.decodeIfPresent([String].self, forKey: .codeOn)
            }
            /// the code asked on a phone, or nil
            var phoneCode: String? { (codeOn ?? ["tablet", "phone"]).contains("phone") ? code : nil }
        }
    }
    struct Climate: Decodable, Equatable { var entity: String; var name: String; var temperatureSensor: String? }
    struct Gate: Decodable, Equatable { var entity: String; var name: String; var alertAfterMinutes: Double? }
    /// One garage door or gate (`home.gates`): `command` is what opens it, `sensor` (optional) says whether it is open.
    struct GateEntry: Decodable, Equatable { var name: String; var type: String; var command: String; var pedestrian: String?; var pedestrianSeconds: Double?; var pedestrianSensor: String?; var closesByItself: Bool?; var hold: String?; var pedestrianHold: String?; var sensor: String?; var openSeconds: Double?; var travelSeconds: Double?; var alertAfterMinutes: Double }
    struct Cinema: Decodable, Equatable {
        var toggle: String
        @OrEmpty var dimLights: [String]
        var screen: Screen?
        var projector: OnOff?
        var amplifier: String?
        var light: String?
        var player: Player?
        struct Screen: Decodable, Equatable { var down: String; var up: String }
        struct Player: Decodable, Equatable { var name: String; var media: String; var remote: String }
    }
    /// Two entities or two texts named `on` and `off`.
    struct OnOff: Decodable, Equatable { var on: String; var off: String }
    struct Alerts: Decodable, Equatable {
        @OrEmpty var batteries: [String]
        var batteryLow: Double?
        var vigilance: String?
        var nextRain: String?
        @OrEmpty var people: [PersonAlert]
        struct PersonAlert: Decodable, Equatable { var name: String; var sensor: String }
    }

    struct Cover: Decodable, Equatable, Identifiable { var id: String; var entity: String; var name: String; var group: String; var window: Bool? }

    struct Movies: Decodable, Equatable {
        var server: String
        var playScript: String
        @OrEmpty var tvs: [TV]
        struct TV: Decodable, Equatable { var media: String; var remote: String; var name: String; var plexKeyword: String; var `where`: String; var remoteTitle: String }
    }

    struct Gaming: Decodable, Equatable {
        var name: String
        var console: String
        var account: Account?
        var power: String?
        var rawgKey: String?
        var trailerSound: TrailerSound?
        var wikipedia: String?
        struct Account: Decodable, Equatable {
            var status: String?; var lastOnline: String?; var nowPlaying: String?; var trophyLevel: String?; var onlineId: String?; var avatar: String?
            var plus: String?; var nextLevel: String?; var platinum: String?; var gold: String?; var silver: String?; var bronze: String?
        }
        struct TrailerSound: Decodable, Equatable { var player: String; var volume: Double?; var restore: Double? }
    }

    struct Music: Decodable, Equatable {
        var player: String
        @OrEmpty var speakers: [Speaker]
        var playlist: String?
        struct Speaker: Decodable, Equatable { var entity: String; var name: String; @OrEmpty var members: [String]; var icon: String? }
    }

    struct Energy: Decodable, Equatable {
        var autonomy: String?; var selfConsumption: String?
        var battery: String?; var batteryCapacityKwh: Double?; var batteryNote: String?; var batteryScaleKwh: Double?
        var batteryState: String?
        var solar: String?; var grid: String?; var green: String?; var discharge: String?; var charge: String?
        var power: String?; var gas: String?
        /// Details of the consumption on the day chart: one line each, on the tablet and on the iPhone (the first three).
        @OrEmpty var consumers: [Consumer]
        var rate: Rate?
        struct Consumer: Decodable, Equatable { var entity: String; var name: String }
        struct Rate: Decodable, Equatable {
            var name: String
            var today: String
            var tomorrow: String?
            @OrEmpty var colours: [Colour]
            struct Colour: Decodable, Equatable { var state: String; var name: String; var tone: String; var alert: String?; var left: String? }
        }
    }

    struct Device: Decodable, Equatable {
        var entity: String; var name: String; var icon: String; var on: String?; var off: String?; var mode: String?
        // the pool pump only
        var boost: String?; var program: String?; var remaining: String?; var labels: [String: String]?
    }
    struct Probe: Decodable, Equatable { var entity: String; var name: String }
    struct Outdoor: Decodable, Equatable {
        var pool: String?
        var poolName: String?
        var poolProbe: Probe?
        var poolDevice: Device?
        var poolDevices: [Device]?
        @OrEmpty var devices: [Device]
    }

    struct Heating: Decodable, Equatable {
        @OrEmpty var zones: [Zone]
        var mode: Mode?
        @OrEmpty var actions: [Action]
        @OrEmpty var readings: [Reading]
        var machine: Machine?
        struct Machine: Decodable, Equatable {
            var name: String; var icon: String; var mode: String; var labels: [String: String]?
            var stop: String?; var cooling: String?; var temperature: String?; var temperatureName: String?
            var readings: [Reading]?; var error: String?; var absence: Absence?
            struct Absence: Decodable, Equatable { var entity: String; var from: String?; var to: String?; var temperature: String?; var coolingTemperature: String? }
        }
        struct Temperature: Decodable, Equatable { var name: String; var entity: String; var cooling: String?; var when: String? }
        struct Override: Decodable, Equatable { var entity: String; var remaining: String?; var duration: String? }
        struct Zone: Decodable, Equatable {
            var name: String; var icon: String
            var entity: String?; var temperature: String?; var humidity: String?; var setpoint: String?
            var readOnly: Bool?; var modes: [String]?; var fanModes: [String: String]?; var home: Bool?
            var temperatures: [Temperature]?; var profile: String?; var coolingProfile: String?; var override: Override?
        }
        struct Mode: Decodable, Equatable { var entity: String; var name: String; var labels: [String: String]? }
        struct Action: Decodable, Equatable { var entity: String; var name: String; var icon: String; var detail: String?; var home: Bool? }
        struct Reading: Decodable, Equatable { var name: String; var entity: String; var icon: String? }
    }

    struct Cleaning: Decodable, Equatable {
        @OrEmpty var robots: [Robot]
        struct Robot: Decodable, Equatable {
            var entity: String; var name: String; var model: String?
            var battery: String?; var mode: String?; var modes: Modes?; var modeLabels: [String: String]?; var error: String?
            var kinds: String?; var currentRoom: String?
            var progress: String?; var cleanedArea: String?; var alerts: [String]?
            @OrEmpty var rooms: [Room]
            @OrEmpty var zones: [Zone]
            struct Room: Decodable, Equatable { var area: String; var name: String }
            struct Zone: Decodable, Equatable, Identifiable { var id: String; var name: String; var icon: String?; @OrEmpty var rooms: [String] }
            struct Modes: Decodable, Equatable {
                @OrEmpty var kinds: [Choice]
                @OrEmpty var levels: [Choice]
                var options: [String: [String: String]]?
                var `default`: Default?
                struct Choice: Decodable, Equatable, Identifiable { var id: String; var label: String; var icon: String? }
                struct Default: Decodable, Equatable { var kind: String; var level: String }
            }
        }
    }

    struct Cameras: Decodable, Equatable {
        @OrEmpty var list: [Camera]
        var doorbell: Doorbell?
        @OrEmpty var security: [String]
        var eventsRoot: String?
        struct Camera: Decodable, Equatable {
            var entity: String; var name: String; var person: String?; var live: Bool?
            /// Buttons under the live picture (a gate, a light…).
            @OrEmpty var actions: [Action]
        }
        struct Action: Decodable, Equatable { var entity: String; var name: String; var icon: String }
        struct Doorbell: Decodable, Equatable { var event: String; var camera: String }
    }

    struct Lighting: Decodable, Equatable {
        @OrEmpty var rows: [Row]
        @OrEmpty var lights: [Light]
        @OrEmpty var scenes: [Scene]
        /// A row of the Lighting screen: the lights of a room, or the scenes.
        struct Row: Decodable, Equatable { var type: String; var room: String? }
        struct Light: Decodable, Equatable, Identifiable { var id: String; var entity: String; var name: String; var room: String; var icon: String; var presence: String?; var dimmable: Bool? }
        struct Scene: Decodable, Equatable, Identifiable { var id: String; var entity: String; var name: String; var icon: String }
    }

    struct Person: Decodable, Equatable { var name: String; var entity: String; var avatar: String? }
    struct Calendar: Decodable, Equatable { var entity: String; var name: String; var source: String?; var people: String? }

    struct Sidebar: Decodable, Equatable {
        var weather: String?; var sun: String?; var outdoorTemperature: String?; var outdoorHumidity: String?
        @OrEmpty var indoor: [Indoor]
        var pool: String?
        struct Indoor: Decodable, Equatable { var label: String; var icon: String; var tone: String?; var temperature: String; var humidity: String? }
    }

    /// Reads what `paddock/config` answered (the JSON of its `result`).
    static func decode(_ data: Data) throws -> PaddockConfig { try JSONDecoder().decode(PaddockConfig.self, from: data) }
}

/// A list that is empty when the file leaves it out. A list that is there is read strictly: a mistake in one item is an error.
@propertyWrapper
struct OrEmpty<Item: Decodable & Equatable>: Decodable, Equatable {
    var wrappedValue: [Item]
    init(wrappedValue: [Item] = []) { self.wrappedValue = wrappedValue }
    init(from decoder: Decoder) throws { wrappedValue = try [Item](from: decoder) }
}

extension KeyedDecodingContainer {
    func decode<Item>(_ type: OrEmpty<Item>.Type, forKey key: Key) throws -> OrEmpty<Item> {
        try decodeIfPresent(type, forKey: key) ?? OrEmpty()
    }
}
