import Foundation

struct DailyForecast: Identifiable {
    let id: Date
    var date: Date { id }
    let condition: String
    let high: Double?
    let low: Double?
    let precip: Double?
    let precipProb: Double?
}

struct CalEvent: Identifiable {
    let id = UUID()
    let summary: String
    let start: Date
    let end: Date
    let allDay: Bool
    let location: String?
    let description: String?
}

struct EnergyDay {
    var solar: [Double]       // 48 demi-heures, kWh
    var cons: [Double]
    var solarTotal: Double { solar.reduce(0, +) }
    var gridTotal: Double
    var consTotal: Double { cons.reduce(0, +) }
    var autonomy: Double?     // % du jour
    var selfUse: Double?
    /// the end of the last measure, in seconds since midnight
    var upTo: TimeInterval
    var consumers: [String: [Double]] = [:]   // par entité de energy.consumers, 48 demi-heures, kWh
    /// les zones de « Provenance » : vide sans aucun capteur de soleil utilisé ou de batterie
    var sources: [EnergySources.Band] = []
}

struct PlaylistItem: Identifiable, Hashable {
    let id: String            // media_content_id
    let title: String
    let type: String
    let thumb: String?
}

struct Playlist { let title: String; let uri: String; let items: [PlaylistItem] }
/// Une playlist proposée dans le sélecteur (bibliothèque Music Assistant).
struct PlaylistRef: Identifiable, Hashable { let id: String; let title: String; let type: String }
/// Titre touché dont on attend le démarrage (retour visuel immédiat).
struct PendingTrack: Equatable { let id: String; let title: String; let at: Date }

/// What a tap on a detection's notification asks to see.
struct EventRequest: Identifiable, Equatable {
    let camera: String
    let sent: Date
    var id: String { camera + "\(sent.timeIntervalSince1970)" }
}

/// Une détection enregistrée par le plugin eufy (images + vidéo regroupées à moins de 60 s).
struct CamEvent: Identifiable, Hashable {
    var id: String { dir + "\(date.timeIntervalSince1970)" }
    let dir: String          // dossier = caméra (« Salon », « Entree »…)
    let date: Date
    var end: Date
    var kind: String         // person, motion, event, pet, vehicle
    var image: String?       // media_content_id
    var video: String?
    var cameraName: String { dir.hasPrefix("Sonnette") ? "Sonnette" : dir.replacingOccurrences(of: "_", with: " ") }
    var kindLabel: String {
        switch kind {
        case "person": "Personne"; case "motion": "Mouvement"; case "pet": "Animal"; case "vehicle": "Véhicule"
        case "event": dir.hasPrefix("Sonnette") ? "Sonnette" : "Événement"
        default: kind.capitalizedFirst
        }
    }
}

struct SeriesPoint: Identifiable { let id = UUID(); let date: Date; let value: Double }

enum ClimRange: String, CaseIterable, Identifiable { case day = "24 h", week = "7 j", month = "30 j"; var id: String { rawValue }
    var hours: Double { switch self { case .day: 24; case .week: 168; case .month: 720 } } }
