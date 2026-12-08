import SwiftUI

/// Police Manrope (OFL) embarquée, graisses statiques générées depuis la police variable.
enum MW: String { case light = "Light", regular = "Regular", medium = "Medium", semibold = "SemiBold", bold = "Bold", heavy = "ExtraBold" }

extension Font {
    /// Manrope à taille fixe (la maquette est dessinée au point près).
    static func m(_ size: CGFloat, _ w: MW = .regular) -> Font { .custom("Manrope-\(w.rawValue)", fixedSize: size) }
}

extension View {
    /// chiffres tabulaires, comme `font-variant-numeric: tabular-nums`
    func tnum() -> some View { monospacedDigit() }
}
