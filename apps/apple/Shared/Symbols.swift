import Foundation

/// paddock.yaml names icons the way the tablet draws them (Material Symbols). The Apple apps draw SF Symbols:
/// this table gives the one that corresponds, and a plain one for a name it does not know.
enum Symbols {
    private static let table: [String: String] = [
        // lights
        "light": "lamp.ceiling.fill", "lightbulb": "lightbulb.fill", "table_lamp": "lamp.desk.fill", "floor_lamp": "lamp.floor.fill",
        "wb_iridescent": "light.strip.2.fill", "light_group": "light.recessed.3.fill", "tv": "tv.fill", "desktop_windows": "display", "monitor": "display",
        "movie": "film.fill", "theaters": "film.fill", "wall_lamp": "lamp.ceiling.fill", "highlight": "flashlight.on.fill",
        // scenes and moments
        "wb_twilight": "sunset.fill", "wb_sunny": "sun.max.fill", "landscape": "mountain.2.fill", "bedtime": "moon.fill", "nightlight": "moon.stars.fill",
        "auto_awesome": "sparkles", "bolt": "bolt.fill", "schedule": "clock.fill", "logout": "figure.walk.departure", "login": "figure.walk.arrival",
        "flight_takeoff": "airplane.departure", "celebration": "party.popper.fill", "local_fire_department": "flame.fill", "fireplace": "fireplace.fill",
        // rooms
        "home": "house.fill", "desk": "desktopcomputer", "bed": "bed.double.fill", "weekend": "sofa.fill", "chair": "sofa.fill", "kitchen": "refrigerator.fill",
        "bathtub": "bathtub.fill", "shower": "shower.fill", "garage": "door.garage.closed", "gate": "door.sliding.right.hand.closed", "garage_door": "door.garage.closed", "garage_door_open": "door.garage.open", "roofing": "house.lodge.fill", "window": "window.casement",
        "door_front": "door.left.hand.closed", "stairs": "stairs", "child_care": "figure.and.child.holdinghands",
        // outdoor and devices
        "park": "tree.fill", "forest": "tree.fill", "yard": "leaf.fill", "grass": "leaf.fill", "valve": "spigot.fill", "water_drop": "drop.fill", "pool": "figure.pool.swim",
        "power": "power", "outlet": "powerplug.fill", "power_settings_new": "power", "mode_fan": "fan.fill", "air": "wind", "thermostat": "thermometer.medium", "heat_pump": "fan.fill", "water_heater": "drop.fill",
        "blinds": "blinds.horizontal.closed", "roller_shades": "blinds.horizontal.closed", "sprinkler": "sprinkler.and.droplets.fill", "ev_station": "ev.charger.fill",
        "adjust": "smallcircle.filled.circle", "volume_off": "speaker.slash.fill", "speed": "bolt.fill",
        // speakers: Apple's own devices keep Apple's own symbols in these apps
        "speaker": "hifispeaker.fill", "speaker_group": "hifispeaker.2.fill", "round_speaker": "homepodmini.fill", "round_speaker_pair": "homepodmini.2.fill",
    ]

    /// The SF Symbol for a Material Symbols name; `fallback` when the name is unknown or missing.
    static func sf(_ material: String?, _ fallback: String) -> String {
        guard let material, !material.isEmpty else { return fallback }
        return table[material] ?? fallback
    }
}
