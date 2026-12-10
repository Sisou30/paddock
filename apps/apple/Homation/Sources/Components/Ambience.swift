import SwiftUI

/// Fonds vivants des cartes : un feu pendant que le chauffage tourne, la ligne d'eau de la piscine
/// (calme, puis agitée avec des bulles quand la pompe tourne).
/// Même dessin et mêmes réglages que sur la tablette (Paddock, `packages/ui/src/components/Ambience`) ;
/// ici tout est tracé image par image dans un `Canvas`, le téléphone a la puissance pour.
/// Rien ne bouge si « Réduire les animations » est activé.

// MARK: - Hasard

/// Nombre 0…1 tiré d'un couple d'entiers : toujours le même pour le même couple.
private func chance(_ a: Int, _ b: Int) -> Double {
    var x = UInt64(bitPattern: Int64(a)) &* 0x9E37_79B9_7F4A_7C15 &+ UInt64(bitPattern: Int64(b)) &* 0xC2B2_AE3D_27D4_EB4F
    x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
    x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
    x ^= x >> 31
    return Double(x % 1_000_000) / 1_000_000
}

/// Valeur 0…1 qui varie en douceur avec `t`, sans jamais se répéter (une par `seed`).
private func drift(_ t: Double, _ seed: Int) -> Double {
    let whole = floor(t), part = t - whole
    let ease = part * part * (3 - 2 * part)
    return chance(Int(whole), seed) * (1 - ease) + chance(Int(whole) + 1, seed) * ease
}

private func mix(_ from: Double, _ to: Double, _ amount: Double) -> Double { from + (to - from) * amount }

// MARK: - Feu

/// Le feu est dessiné, pas assemblé à partir de formes fixes qu'on étire : le contour d'une flamme change sans arrêt.
/// - chaque flamme danse : une onde remonte le long de sa colonne, petite au pied, large à la pointe ;
/// - elle respire : sa hauteur et sa largeur ne se posent jamais, et de temps en temps elle jaillit ;
/// - un courant d'air la traverse : les voisines se courbent du même côté au même moment ;
/// - des flammèches quittent les pointes, un cœur ambre suit chaque flamme, quelques étincelles montent.

/// Une flamme à un instant.
private struct Dancer {
    /// Pied : son milieu, sa hauteur dans la carte, sa demi-largeur
    var x, foot, half: Double
    var tall: Double
    /// Écart de la pointe, en part de la hauteur ; ondes le long de la flamme ; balancements par seconde
    var sway, waves, speed: Double
    /// Inclinaison donnée par le courant d'air, en degrés
    var lean: Double
    var seed: Double

    /// Où passe la colonne de la flamme à la hauteur `s` (0 au pied, 1 à la pointe), par rapport à son pied.
    func spine(_ s: Double, _ t: Double) -> Double {
        let first = sin(2 * .pi * (waves * s - speed * t) + seed)
        let second = sin(2 * .pi * (2.3 * waves * s - 1.9 * speed * t) + seed * 1.7)
        return tall * sway * (pow(s, 1.4) * first + 0.4 * s * s * second) + tan(lean * .pi / 180) * tall * s * s
    }
}

/// Contour fermé passant par les points, arrondi à chacun sauf à `sharp`.
private func trace(_ path: inout Path, _ points: [CGPoint], sharp: Int) {
    func middle(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
    let last = points.count - 1
    path.move(to: points[0])
    for i in 1 ..< last {
        if i == sharp { path.addLine(to: points[i]); continue }
        path.addQuadCurve(to: i + 1 == sharp || i + 1 == last ? points[i + 1] : middle(points[i], points[i + 1]), control: points[i])
    }
    path.addLine(to: points[last])
    path.closeSubpath()
}

private let steps = 14

/// Ajoute une flamme : pied droit, ventre, pointe effilée, courbée par sa colonne. `ground` : le bas de la carte.
private func flame(_ path: inout Path, _ f: Dancer, _ t: Double, ground: Double) {
    var left: [CGPoint] = [], right: [CGPoint] = []
    for i in 0 ... steps {
        let s = Double(i) / Double(steps)
        let ripple = 1 + 0.14 * sin(2 * .pi * (1.7 * f.waves * s - 1.4 * f.speed * t) + f.seed * 2.3)
        let half = f.half * pow(1 - s, 0.85) * (1 + 1.1 * s * (1 - s)) * ripple
        let x = f.x + f.spine(s, t), y = f.foot - s * f.tall
        left.append(CGPoint(x: x - half, y: y)); right.append(CGPoint(x: x + half, y: y))
    }
    // on monte par la gauche, on passe la pointe (laissée vive), on redescend par la droite
    trace(&path, [CGPoint(x: f.x - f.half, y: ground)] + left + Array(right.reversed().dropFirst()) + [CGPoint(x: f.x + f.half, y: ground)], sharp: steps + 1)
}

/// Ajoute une flammèche détachée : une petite goutte, pointe en haut.
private func lick(_ path: inout Path, x: Double, y: Double, size: Double, bend: Double) {
    var left: [CGPoint] = [], right: [CGPoint] = []
    for i in 0 ... 6 {
        let s = Double(i) / 6
        let half = size * pow(sin(.pi * min(1, s * 1.15)), 0.8) * (1 - 0.55 * s)
        let cx = x + bend * s * s
        left.append(CGPoint(x: cx - half, y: y - s * size * 3)); right.append(CGPoint(x: cx + half, y: y - s * size * 3))
    }
    trace(&path, left + Array(right.reversed().dropFirst()), sharp: 6)
}

/// Un feu bas le long du bas de la carte pendant que `active`.
/// `height` : jusqu'où il monte, en part de la carte (plus haut quand quelque chose d'opaque couvre le bas).
struct Flames: View {
    var active: Bool
    var height: Double = 0.36
    @Environment(\.pal) private var pal
    @Environment(\.accessibilityReduceMotion) private var still
    /// Chaque feu est tiré au hasard : aucun ne ressemble au précédent.
    @State private var seed = Int.random(in: 0 ..< 1000)
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 40, paused: !active || still)) { timeline in
            Canvas { context, size in
                draw(&context, width: size.width, height: size.height, t: timeline.date.timeIntervalSince(start))
            }
        }
        .opacity(active ? 1 : 0)
        .animation(.easeInOut(duration: 0.9), value: active)
        .allowsHitTesting(false)
    }

    /// Le courant d'air, en degrés d'inclinaison : il traverse la carte, les voisines penchent ensemble.
    private func wind(_ t: Double, _ x: Double) -> Double {
        let s = Double(seed)
        return 5.5 * sin(0.52 * t - x * 2.2 + s) + 3.2 * sin(1.57 * t - x * 2.2 + s * 1.7) + 2 * sin(3.67 * t - x * 2.2 + s * 2.3)
    }

    private func draw(_ context: inout GraphicsContext, width: Double, height tile: Double, t: Double) {
        let band = tile * height, ground = tile + 4
        var back = Path(), front = Path()
        let count = 9
        for i in 0 ..< count {
            let me = seed + i * 31
            let x = (Double(i) + 0.5 + (chance(me, 1) - 0.5) / 2) / Double(count)
            // elle respire, et de temps en temps elle jaillit
            let burst = drift(t * 1.3, me + 3)
            let tall = band * mix(0.55, 1, chance(me, 2)) * (0.72 + 0.34 * drift(t * 2.4, me + 4) + (burst > 0.7 ? (burst - 0.7) * 0.9 : 0))
            var dancer = Dancer(x: x * width, foot: tile, half: width * mix(0.13, 0.2, chance(me, 5)) / 2, tall: tall,
                                sway: mix(0.1, 0.2, chance(me, 6)), waves: mix(0.45, 0.8, chance(me, 7)), speed: mix(0.9, 1.5, chance(me, 8)),
                                lean: wind(t, x), seed: Double(me))
            flame(&back, dancer, t, ground: ground)

            // une flammèche quitte la pointe, monte en s'amincissant, puis la flamme attend avant la suivante
            let turn = t / mix(1.0, 2.3, chance(me, 9)) + chance(me, 10)
            let life = Int(floor(turn)), moment = turn - floor(turn)
            let lasts = mix(0.3, 0.5, chance(life, me + 11))
            if moment < lasts {
                let q = moment / lasts, up = 1 - (1 - q) * (1 - q)
                lick(&back, x: dancer.x + dancer.spine(0.9, t) + dancer.lean * 0.5 * up,
                     y: tile - tall * 0.9 - band * mix(0.25, 0.6, chance(life, me + 12)) * up,
                     size: dancer.half * 0.2 * pow(1 - q, 1.3), bend: dancer.lean * 0.4)
            }

            // le cœur chaud suit sa flamme, un rien en retard
            dancer.half *= 0.5; dancer.tall *= 0.55
            flame(&front, dancer, t - 0.06, ground: ground)
        }
        // un seul remplissage par couleur : les flammes qui se chevauchent se lisent comme un seul aplat
        context.opacity = 0.2
        context.fill(back, with: .color(pal.coral))
        context.opacity = 0.17
        context.fill(front, with: .color(pal.accent))

        // étincelles : de loin en loin, une monte au-dessus du feu et s'éteint
        for i in 0 ..< 5 {
            let me = seed + 500 + i * 17
            let turn = t / mix(2.4, 4.8, chance(me, 1)) + chance(me, 2)
            let life = Int(floor(turn)), moment = turn - floor(turn)
            let lasts = mix(0.25, 0.4, chance(life, me + 3))
            guard moment < lasts else { continue }
            let q = moment / lasts, up = 1 - (1 - q) * (1 - q)
            let x = mix(0.08, 0.92, chance(life, me + 4))
            let dot = mix(2.5, 4, chance(me, 5)) * mix(1, 0.4, q)
            let cx = x * width + mix(-18, 18, chance(life, me + 6)) * up + wind(t, x) * 1.5 * up
            let cy = tile - band * 0.35 - mix(0.5, 1.3, chance(life, me + 7)) * band * up
            context.opacity = 0.6 * (q < 0.15 ? q / 0.15 : 1 - (q - 0.15) / 0.85)
            context.fill(Path(ellipseIn: CGRect(x: cx - dot / 2, y: cy - dot / 2, width: dot, height: dot)), with: .color(pal.accent))
        }
        context.opacity = 1
    }
}

// MARK: - Eau

/// Une ligne d'eau en travers de la carte, la moitié basse sous l'eau.
/// Calme par défaut ; `stirred` (une pompe tourne) la rend clapoteuse et fait monter des bulles.
struct Water: View {
    var stirred = false
    @Environment(\.pal) private var pal
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var start = Date()

    /// Une vague : hauteur de sa ligne moyenne au-dessus de l'eau, creux, longueur (en largeurs de carte),
    /// secondes pour traverser la carte (négatif : vers la gauche) et opacité.
    private struct Wave { let above, swell, length, crossing, opacity: Double }
    private let calm = [Wave(above: 8, swell: 2.6, length: 1, crossing: 23, opacity: 0.10), Wave(above: 2, swell: 2.2, length: 1, crossing: -15, opacity: 0.12)]
    private let rough = [Wave(above: 10, swell: 6, length: 0.5, crossing: 7, opacity: 0.10), Wave(above: 2, swell: 4, length: 1.0 / 3, crossing: -4.5, opacity: 0.13)]

    var body: some View {
        ZStack {
            surface(calm, bubbles: false, moving: !stirred).opacity(stirred ? 0 : 1)
            surface(rough, bubbles: true, moving: stirred).opacity(stirred ? 1 : 0)
        }
        .animation(.easeInOut(duration: 0.9), value: stirred)
        .allowsHitTesting(false)
    }

    private func surface(_ waves: [Wave], bubbles: Bool, moving: Bool) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 40, paused: !moving || still)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSince(start)
                let size = (width: Double(size.width), height: Double(size.height))
                let top = size.height * 0.46
                // l'eau agitée monte et descend d'un bloc
                let bob = bubbles ? 2.5 * sin(t * 1.85) : 0
                for wave in waves {
                    var path = Path()
                    path.move(to: CGPoint(x: 0, y: size.height))
                    for x in stride(from: 0.0, through: size.width + 4, by: 4) {
                        let turn = x / (size.width * wave.length) - t / (wave.crossing * wave.length)
                        path.addLine(to: CGPoint(x: x, y: top - wave.above + bob + wave.swell * sin(turn * 2 * .pi)))
                    }
                    path.addLine(to: CGPoint(x: size.width, y: size.height))
                    path.closeSubpath()
                    context.opacity = wave.opacity
                    context.fill(path, with: .color(pal.blueText))
                }
                guard bubbles else { return }
                for i in 0 ..< 8 {
                    let rise = mix(2.9, 5.0, chance(i, 1))
                    let turn = t / rise + chance(i, 2)
                    let life = Int(floor(turn)), q = turn - floor(turn)
                    let round = mix(5, 11, chance(i, 3))
                    let depth = size.height - top
                    let centre = CGPoint(x: (Double(i) + mix(0.2, 0.8, chance(life, i + 4))) / 8 * size.width + 3 * sin(t * 5 / rise * 2.5 + Double(i)),
                                         y: size.height + depth * (0.12 - 1.08 * q * q))
                    context.opacity = 0.55 * (q < 0.12 ? q / 0.12 : q > 0.8 ? (1 - q) / 0.2 : 1)
                    context.stroke(Path(ellipseIn: CGRect(x: centre.x - round / 2, y: centre.y - round / 2, width: round, height: round)), with: .color(pal.blueText), lineWidth: 1.5)
                }
            }
        }
    }
}
