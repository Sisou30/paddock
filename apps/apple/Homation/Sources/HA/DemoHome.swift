import Foundation

/// A pretend Home Assistant inside the app: the example home of the repository (`paddock.example.json`), nothing real.
/// For a first look without a server, for the App Store screenshots and for Apple's review (no Home Assistant there).
/// It answers what the screens ask; switching things changes them here only. Nothing leaves the device.
/// The same home as `scripts/mock_ha.py`, which plays it over the network for the simulator.
@MainActor
final class DemoHome {
    var stateChanged: ((String, HAEntity?) -> Void)?
    var event: ((Int, [String: Any]) -> Void)?

    let config: [String: Any]
    private var states: [String: [String: Any]] = [:]
    private var automations: [[String: Any]] = []
    private var automationsWatch: Int?
    /// The alarm of the example home: it goes through its states here, nothing else
    private var alarm: [String: Any] = [
        "settings": ["sensors": ["binary_sensor.front_door"], "exit": 30, "entry": 30, "duration": 3, "auto_arm": false,
                     "zone": "zone.home", "ignore_untracked": false, "silent": true, "notify": [] as [String]],
        "notifiers": [["service": "mobile_app_iphone", "name": "Iphone"]],
        "has_code": false, "log": [] as [[String: Any]], "locked_until": NSNull(),
    ]
    private var alarmWatch: Int?
    private let now = Date()

    /// The example home bundled with the app, or nil if the file is missing.
    static func load() -> DemoHome? {
        guard let url = Bundle.main.url(forResource: "paddock.example", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              var config = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        // the example home has a second one, for the documentation: nothing answers there in the demo
        config["multiHome"] = nil
        return DemoHome(config: config)
    }

    init(config: [String: Any]) {
        self.config = config
        for (n, id) in Self.entityIDs(in: config).enumerated() {
            let (s, attrs) = Self.state(id, n, now: now)
            let stamp = HADate.iso(now.addingTimeInterval(-Double(10 + n) * 60))
            states[id] = ["entity_id": id, "state": s, "attributes": attrs, "last_changed": stamp, "last_updated": stamp]
        }
        // the zone the alarm arms from: an imaginary home in the middle of nowhere
        states["zone.home"] = ["entity_id": "zone.home", "state": "0", "last_changed": HADate.iso(now), "last_updated": HADate.iso(now),
                               "attributes": ["friendly_name": "Maison", "latitude": 0.0, "longitude": 0.0, "radius": 100]]
        alarm["state"] = ["state": "disarmed", "since": HADate.iso(now.addingTimeInterval(-3600))]
        #if DEBUG
        // captures : `-demoAlarm pending` ou `triggered`
        if let st = UserDefaults.standard.string(forKey: "demoAlarm"), !st.isEmpty {
            alarm["state"] = ["state": st, "since": HADate.iso(now), "until": HADate.iso(now.addingTimeInterval(28)), "sensor": "binary_sensor.front_door"]; alarm["has_code"] = true
        }
        #endif
        // two examples, so that the screen has something to show
        automations = [
            ["id": "a1b2c3d4e5f6", "name": "Départ", "icon": "logout", "enabled": true, "trigger": ["type": "manual"],
             "actions": [["entity": "light.living_room", "do": "off"], ["entity": "cover.living_room", "do": "close"]]],
            ["id": "f6e5d4c3b2a1", "name": "Entrée de nuit", "icon": "lightbulb", "enabled": true,
             "trigger": ["type": "sensor", "entity": "binary_sensor.front_door", "event": "on"],
             "conditions": [["type": "sun", "state": "night"]], "offAfter": 5,
             "actions": [["entity": "light.living_room", "do": "brightness", "value": 40]]],
        ]
    }

    func entities() -> [HAEntity] { states.keys.sorted().compactMap { states[$0].flatMap(HAEntity.init(json:)) } }

    // MARK: - what Home Assistant would answer

    func answer(_ m: [String: Any], id: Int) throws -> Any? {
        let type = m["type"] as? String ?? ""
        switch type {
        case "get_states": return states.keys.sorted().compactMap { states[$0] }
        case "paddock/config": return config
        case "call_service": return service(m)
        case "recorder/statistics_during_period": return statistics(m)
        case "history/history_during_period": return history(m)
        case "paddock/automations/subscribe":
            automationsWatch = id
            Task { @MainActor in self.sendAutomations() }   // after the answer, as Home Assistant does
            return nil
        case "paddock/automations/save":
            guard var item = m["item"] as? [String: Any] else { return nil }
            let uid = item["id"] as? String ?? String(UUID().uuidString.lowercased().filter(\.isHexDigit).prefix(12))
            item["id"] = uid
            automations.removeAll { $0["id"] as? String == uid }
            automations.append(item)
            Task { @MainActor in self.sendAutomations() }
            return item
        case "paddock/automations/delete":
            automations.removeAll { $0["id"] as? String == m["automation"] as? String }
            Task { @MainActor in self.sendAutomations() }
            return nil
        case "paddock/alarm/subscribe":
            alarmWatch = id
            Task { @MainActor in self.sendAlarm() }
            return nil
        case "paddock/alarm/save":
            guard let settings = m["settings"] as? [String: Any] else { return nil }
            alarm["settings"] = settings
            sendAlarm()
            return alarm["settings"]
        case "paddock/alarm/arm":
            let exit = ((alarm["settings"] as? [String: Any])?["exit"] as? Int) ?? 0
            setAlarm("arming", until: Date().addingTimeInterval(Double(exit)))
            let since = (alarm["state"] as? [String: Any])?["since"] as? String
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(exit))
                if (self.alarm["state"] as? [String: Any])?["since"] as? String == since { self.setAlarm("armed") }
            }
            return nil
        case "paddock/alarm/disarm":
            setAlarm("disarmed")
            return nil
        case "paddock/alarm/test_notify":
            return nil
        case "paddock/alarm/set_code":
            throw HAError.server("Pas disponible dans la démo", code: "invalid_alarm")
        default:
            // cameras, media libraries, the movie server: nothing to show in the demo
            if ["camera/", "media_source/", "media_player/"].contains(where: type.hasPrefix) {
                throw HAError.server("Pas disponible dans la démo", code: "unknown_command")
            }
            return nil
        }
    }

    private func setAlarm(_ state: String, until: Date? = nil) {
        let at = HADate.iso(Date())
        var s: [String: Any] = ["state": state, "since": at]
        if let until { s["until"] = HADate.iso(until) }
        alarm["state"] = s
        alarm["log"] = ((alarm["log"] as? [[String: Any]]) ?? []) + [["at": at, "what": state]]
        sendAlarm()
    }

    private func sendAlarm() {
        guard let alarmWatch else { return }
        event?(alarmWatch, alarm)
    }

    private func sendAutomations() {
        guard let automationsWatch else { return }
        event?(automationsWatch, ["items": automations])
    }

    // MARK: services

    private func service(_ m: [String: Any]) -> Any? {
        let domain = m["domain"] as? String ?? "", name = m["service"] as? String ?? ""
        let data = m["service_data"] as? [String: Any] ?? [:]
        let target = (m["target"] as? [String: Any])?["entity_id"] ?? data["entity_id"]
        let ids = (target as? [String]) ?? (target as? String).map { [$0] } ?? []

        if domain == "weather" { return ["context": [:], "response": Dictionary(uniqueKeysWithValues: ids.map { ($0, ["forecast": forecast()]) })] }
        if domain == "calendar" { return ["context": [:], "response": Dictionary(uniqueKeysWithValues: ids.map { ($0, ["events": calendar()]) })] }

        for id in ids {
            guard var e = states[id] else { continue }
            var s = e["state"] as? String ?? "off"
            var a = e["attributes"] as? [String: Any] ?? [:]
            switch name {
            case "turn_on": s = id.hasPrefix("media_player.") ? "idle" : "on"
            case "turn_off": s = "off"
            case "toggle": s = s == "on" ? "off" : "on"
            case "open_cover": s = "open"; a["current_position"] = 100
            case "close_cover": s = "closed"; a["current_position"] = 0
            case "set_cover_position": let p = data["position"] as? Int ?? 0; s = p > 0 ? "open" : "closed"; a["current_position"] = p
            case "set_hvac_mode": s = data["hvac_mode"] as? String ?? s
            case "set_temperature": a["temperature"] = data["temperature"]
            case "set_preset_mode": a["preset_mode"] = data["preset_mode"]
            case "select_option": s = data["option"] as? String ?? s
            case "set_value": s = "\(data["value"] ?? data["datetime"] ?? s)"
            case "media_play": s = "playing"
            case "media_pause": s = "paused"
            case "media_play_pause": s = s == "playing" ? "paused" : "playing"
            case "volume_set": a["volume_level"] = data["volume_level"]
            case "start": s = "cleaning"
            case "pause": s = "paused"
            case "return_to_base": s = "returning"
            default: continue
            }
            if domain == "light" {
                if let p = data["brightness_pct"] as? Int { a["brightness"] = Double(p) * 2.55 }
                for k in ["rgb_color", "color_temp_kelvin"] where data[k] != nil { a[k] = data[k] }
            }
            let stamp = HADate.iso(Date())
            e["state"] = s; e["attributes"] = a; e["last_changed"] = stamp; e["last_updated"] = stamp
            states[id] = e
            let entity = HAEntity(json: e)
            Task { @MainActor in self.stateChanged?(id, entity) }
        }
        return ["context": [:]]
    }

    // MARK: made-up data

    private func forecast() -> [[String: Any]] {
        let kinds = ["sunny", "partlycloudy", "cloudy", "rainy", "sunny", "partlycloudy", "rainy"]
        let chances = [10, 20, 40, 80]
        return (0..<10).map { (d: Int) -> [String: Any] in
            var f: [String: Any] = ["datetime": HADate.iso(now.addingTimeInterval(Double(d) * 86400)), "condition": kinds[d % 7]]
            f["temperature"] = 15 + d % 4
            f["templow"] = 7 + d % 3
            f["precipitation"] = d % 3
            f["precipitation_probability"] = chances[d % 4]
            return f
        }
    }

    private func calendar() -> [[String: Any]] {
        let day = Calendar.current.startOfDay(for: now)
        func at(_ days: Double, _ hours: Double) -> String { HADate.iso(day.addingTimeInterval(days * 86400 + hours * 3600)) }
        return [["summary": "Courses", "start": at(0, 18), "end": at(0, 19)],
                ["summary": "Dîner chez des amis", "start": at(1, 20), "end": at(1, 23)],
                ["summary": "Entretien de la chaudière", "start": at(3, 9), "end": at(3, 10)]]
    }

    /// Energy (every 5 minutes, kWh) and temperatures (hourly or daily means) since `start_time`.
    private func statistics(_ m: [String: Any]) -> Any? {
        guard let start = HADate.parse(m["start_time"] as? String) else { return [:] }
        let step: Double = ["5minute": 300, "hour": 3600, "day": 86400][m["period"] as? String ?? ""] ?? 3600
        let mean = (m["types"] as? [String] ?? []).contains("mean")
        var out: [String: Any] = [:]
        for id in m["statistic_ids"] as? [String] ?? [] {
            var points: [[String: Any]] = []
            var t = start
            while t < now {
                let h = Double(Calendar.current.component(.hour, from: t)) + Double(Calendar.current.component(.minute, from: t)) / 60
                var p: [String: Any] = ["start": NSNumber(value: t.timeIntervalSince1970 * 1000)]
                if mean { p["mean"] = 19.5 + 1.5 * sin((h - 9) / 24 * 2 * .pi) }
                else { p["change"] = Self.energy(id, hour: h) }
                points.append(p)
                t = t.addingTimeInterval(step)
            }
            out[id] = points
        }
        return out
    }

    private static func energy(_ id: String, hour h: Double) -> Double {
        let sun = max(0, sin((h - 7) / 12 * .pi)) * 0.32
        if id.contains("solar") || id.contains("production") { return sun }
        if id.contains("discharge") { return (19...23).contains(h) ? 0.04 : 0 }
        if id.contains("charge") { return sun > 0.2 ? 0.06 : 0 }
        if id.contains("green") || id.contains("self") { return min(sun, 0.07) }
        if id.contains("grid") || id.contains("import") { return sun > 0.07 ? 0.005 : 0.05 }
        return 0.03
    }

    /// The last day of a sensor, every 30 minutes, around its current value.
    private func history(_ m: [String: Any]) -> Any? {
        var out: [String: Any] = [:]
        for id in m["entity_ids"] as? [String] ?? [] {
            guard let v = Double(states[id]?["state"] as? String ?? "") else { out[id] = []; continue }
            out[id] = (0..<48).map { i -> [String: Any] in
                let t = now.addingTimeInterval(-Double(47 - i) * 1800)
                return ["s": String(format: "%.1f", v + 1.2 * sin(Double(i) / 48 * 2 * .pi)), "lu": t.timeIntervalSince1970]
            }
        }
        return out
    }

    // MARK: the entities of the example

    /// Every entity id named in the settings.
    static func entityIDs(in value: Any) -> [String] {
        var found = Set<String>()
        func walk(_ v: Any) {
            if let d = v as? [String: Any] { d.values.forEach(walk) }
            else if let l = v as? [Any] { l.forEach(walk) }
            else if let s = v as? String, s.range(of: #"^[a-z_]+\.[a-z0-9_]+$"#, options: .regularExpression) != nil { found.insert(s) }
        }
        walk(value)
        return found.sorted()
    }

    /// A plausible state for an entity, from its domain and its name.
    static func state(_ id: String, _ n: Int, now: Date) -> (String, [String: Any]) {
        let parts = id.split(separator: ".", maxSplits: 1).map(String.init)
        let domain = parts[0], name = parts.count > 1 ? parts[1] : ""
        let a: [String: Any] = ["friendly_name": name.replacingOccurrences(of: "_", with: " ").capitalized]
        func with(_ more: [String: Any]) -> [String: Any] { a.merging(more) { $1 } }
        switch domain {
        case "light": return (n % 2 == 0 ? "on" : "off", with(["brightness": 180, "supported_color_modes": ["brightness"]]))
        case "cover": return (n % 2 == 1 ? "open" : "closed", with(["current_position": n % 2 == 1 ? 100 : 0]))
        case "climate": return ("heat", with(["temperature": 20.5, "current_temperature": 19.8, "hvac_modes": ["off", "heat", "auto"], "hvac_action": "heating", "min_temp": 7, "max_temp": 30]))
        case "weather": return ("partlycloudy", with(["temperature": 14.2, "humidity": 61, "wind_speed": 12, "temperature_unit": "°C"]))
        case "person": return (n % 2 == 0 ? "home" : "not_home", a)
        case "vacuum": return ("docked", with(["battery_level": 92]))
        case "media_player": return ("idle", with(["volume_level": 0.3]))
        case "sun": return ("above_horizon", with(["next_rising": HADate.iso(now.addingTimeInterval(14 * 3600)), "next_setting": HADate.iso(now.addingTimeInterval(4 * 3600))]))
        case "input_text": return ("Une journée calme : 14° dehors, rien de prévu ce soir.", a)
        case "number", "input_number": return ("19.0", with(["min": 7, "max": 30, "step": 0.5]))
        case "datetime", "input_datetime": return ("unknown", a)
        case "select" where name.contains("heat_pump"), "input_select" where name.contains("heat_pump"):
            return ("heating", with(["options": ["stop", "heating", "cooling"]]))
        case "select", "input_select": return ("normal", with(["options": ["normal", "eco", "away"]]))
        case "sensor":
            if name.contains("humidity") { return ("48", with(["unit_of_measurement": "%"])) }
            if name.contains("battery") && !name.contains("energy") { return ("64", with(["unit_of_measurement": "%"])) }
            if name.contains("temperature") || name.contains("setpoint") { return (String(format: "%.1f", 18.5 + Double(n % 5) * 1.3), with(["unit_of_measurement": "°C"])) }
            if name.contains("error") { return ("0", a) }
            if name.contains("profile") { return ("comfort", a) }
            if name.contains("energy") { return (String(format: "%.2f", 2.4 + Double(n % 4) * 1.7), with(["unit_of_measurement": "kWh"])) }
            if name.contains("power") { return ("640", with(["unit_of_measurement": "W"])) }
            if name.contains("rate") { return ("Blue", a) }
            return ("unknown", a)
        default: return ("off", a)
        }
    }
}
