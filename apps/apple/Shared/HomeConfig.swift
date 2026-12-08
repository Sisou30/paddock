import Foundation

/// The home the apps show, until they read `paddock.yaml` from Home Assistant like the tablet does
/// (`paddock/config`). For now this is the fictional home of `paddock.example.yaml`: neutral names,
/// invented entity ids. Nothing about a real home belongs in this file.
enum HomeConfig {
    /// Proposed in the sign-in form; each person types their own address.
    static let defaultURL = "http://homeassistant.local:8123"
    /// Push relay for the doorbell notification (see the plan, notifications): none by default.
    static let pushRelay = ""

    struct Light: Identifiable { let id: String; let entity: String; let name: String; let room: String; let icon: String }
    static let lights: [Light] = [
        .init(id: "living", entity: "light.living_room", name: "Salon", room: "Salon", icon: "lamp.ceiling.fill"),
        .init(id: "tv", entity: "light.tv", name: "Rétroéclairage TV", room: "Salon", icon: "tv.fill"),
        .init(id: "desk", entity: "light.desk", name: "Lampe de bureau", room: "Bureau", icon: "lamp.desk.fill"),
        .init(id: "shelf", entity: "light.shelf", name: "Étagère", room: "Bureau", icon: "light.strip.2.fill"),
        .init(id: "pantry", entity: "light.pantry", name: "Cellier", room: "Autres", icon: "lightbulb.fill")
    ]
    static let lightRooms = ["Salon", "Bureau", "Autres"]
    static let scenes: [(entity: String, name: String, icon: String)] = [
        ("scene.relax", "Détente", "sun.horizon.fill"), ("scene.focus", "Concentration", "mountain.2.fill")
    ]

    struct Cover: Identifiable { let id: String; let entity: String; let name: String }
    static let coverGroups: [(name: String, covers: [Cover])] = [
        ("Salon", [.init(id: "living", entity: "cover.living_room", name: "Fenêtre"), .init(id: "living_2", entity: "cover.living_room_2", name: "Baie")]),
        ("Chambre", [.init(id: "bedroom", entity: "cover.bedroom", name: "Fenêtre")]),
        ("Bureau", [.init(id: "office", entity: "cover.office", name: "Bureau")])
    ]
    static var allCovers: [Cover] { coverGroups.flatMap(\.covers) }

    static let amp = "switch.amplifier", pump = "switch.pool_pump", trees = "switch.garden_lights", plug = "switch.garage_plug"
    static let projectorOn = "script.projector_on", projectorOff = "script.projector_off"
    static let screenDown = "script.screen_down", screenUp = "script.screen_up"
    static let cinema = "input_boolean.cinema_mode"
    static let gate = "cover.garage_door"
    static let office = "cover.office"
    static let climate = "climate.office"
    static let tempIn = "sensor.living_room_temperature", tempBureau = "sensor.office_temperature"
    static let tempOut = "sensor.outdoor_temperature", tempPool = "sensor.pool_temperature"
    static let humIn = "sensor.living_room_humidity", humBureau = "sensor.office_humidity", humOut = "sensor.outdoor_humidity"
    static let weather = "weather.home"
    static let vigilance = "sensor.weather_alert"
    static let nextRain = "sensor.next_rain"
    static let summary = "input_text.daily_summary"

    static let energyAuto = "sensor.autonomy_rate", energySelf = "sensor.self_consumption_rate", battery = "sensor.battery_energy"
    static let batteryCapKwh: Double? = 10
    static let solar = "sensor.solar_energy", grid = "sensor.grid_import_energy", green = "sensor.solar_self_consumed_energy"
    static let discharge = "sensor.battery_discharge_energy", charge = "sensor.battery_charge_energy"

    /// A second robot kept to one room.
    static let vacuum = "vacuum.office_robot"
    static let vacuumBattery = "sensor.office_robot_battery"
    /// The robot of the rest of the house.
    static let vacuumHouse = "vacuum.robot"
    static let vacuumHouseMode = "select.robot_cleaning_mode"
    static let vacuumHouseError = "sensor.robot_error"
    /// its rooms = Home Assistant areas linked to the robot's rooms (vacuum.clean_area)
    static let vacuumRooms: [(area: String, name: String)] = [
        ("living_room", "Salon"), ("kitchen", "Cuisine"), ("bedroom", "Chambre"), ("bathroom", "Salle de bain")
    ]
    /// its modes as "what × how hard": the option of the select for each pair
    static let vacuumKinds: [(id: String, label: String, symbol: String)] = [
        ("vac", "Aspiration", "wind"), ("mop", "Serpillère", "drop.fill"), ("both", "Les deux", "sparkles")
    ]
    static let vacuumLevels: [(id: String, label: String, symbol: String)] = [
        ("normal", "Normal", "smallcircle.filled.circle"), ("deep", "Intensif", "flame.fill")
    ]
    static let vacuumOptions: [String: [String: String]] = [
        "vac": ["normal": "Vacuum", "deep": "Vacuum Deep"],
        "mop": ["normal": "Mop", "deep": "Mop Deep"],
        "both": ["normal": "Vacuum And Mop", "deep": "Vacuum And Mop Deep"]
    ]
    /// mode offered for each new run
    static let vacuumDefault = (kind: "both", level: "normal")
    /// rooms grouped in zones
    static let vacuumZones: [(id: String, name: String, symbol: String, rooms: [String])] = [
        ("living", "Pièces de vie", "sofa.fill", ["living_room", "kitchen"]),
        ("night", "Nuit", "bed.double.fill", ["bedroom", "bathroom"])
    ]
    static let vacuumModes: [String: String] = [
        "Vacuum": "Aspiration", "Vacuum Deep": "Aspiration intensive",
        "Mop": "Lavage", "Mop Deep": "Lavage intensif",
        "Vacuum And Mop": "Aspiration + lavage", "Vacuum And Mop Deep": "Aspiration + lavage intensifs"
    ]
    static let media = "media_player.apple_tv", remote = "remote.apple_tv"

    /// speakers: [player, name, players grouped with it, symbol]
    /// The symbols are Apple's own for its devices: they only have their place in these Apple apps,
    /// not in the web interface.
    static let speakers: [(entity: String, name: String, members: [String], symbol: String)] = [
        ("media_player.living_room", "Salon", ["media_player.living_room_2"], "homepodmini.2.fill"),
        ("media_player.kitchen", "Cuisine", [], "hifispeaker.fill"),
        ("media_player.apple_tv", "Apple TV", [], "appletv.fill")
    ]
    static let defaultSpeaker = "media_player.living_room"
    static let playlistName = "Favourites"

    static let people: [(name: String, entity: String)] = [("Alex", "person.alex"), ("Sam", "person.sam")]
    static let calendars = ["calendar.family"]
    static let batteries = ["sensor.door_sensor_battery"]
    static let batteryLow = 10.0

    // MARK: cameras
    struct Camera: Identifiable { let id: String; let name: String; let person: String }
    static let cameras: [Camera] = [
        .init(id: "camera.front_door", name: "Entrée", person: "binary_sensor.front_door_person"),
        .init(id: "camera.garden", name: "Jardin", person: "binary_sensor.garden_person")
    ]
    static let doorbellEvent = "event.front_door_ring"
    static let doorbellCamera = "camera.front_door"
    static let securityMain = "select.security_mode"
    static let securityAll = ["select.security_mode"]
    /// folder of the pictures and videos of events
    static let eventsRoot = "media-source://media_source/local/eufy_home_security"

    // MARK: gaming (PlayStation Network integration)
    enum PS5 {
        static let name = "PS5"
        static let console = "media_player.playstation_5"
        static let power = "switch.ps5_power"
        static let status = "sensor.my_psn_id_online_status"
        static let lastOnline = "sensor.my_psn_id_last_online"
        static let nowPlaying = "sensor.my_psn_id_now_playing"
        static let trophyLevel = "sensor.my_psn_id_trophy_level"
        static let onlineId = "sensor.my_psn_id_online_id"
        static let avatar = "image.my_psn_id_avatar"
        static let plus = "binary_sensor.my_psn_id_playstation_plus"
        static let nextLevel = "sensor.my_psn_id_next_level"
        static let platinum = "sensor.my_psn_id_platinum_trophies"
        static let gold = "sensor.my_psn_id_gold_trophies"
        static let silver = "sensor.my_psn_id_silver_trophies"
        static let bronze = "sensor.my_psn_id_bronze_trophies"
        /// RAWG id of the PS5 platform
        static let rawgPlatform = 187
    }
    /// Apple TVs that can open a trailer in their YouTube app
    static let appleTVs: [(media: String, name: String)] = [("media_player.apple_tv", "Apple TV du salon")]
}
