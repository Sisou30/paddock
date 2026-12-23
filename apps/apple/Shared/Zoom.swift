import CoreGraphics
import Foundation

/// The limits of a pinched picture.
enum Zoom {
    static let max: CGFloat = 4

    static func scale(_ wanted: CGFloat) -> CGFloat { Swift.min(Swift.max(wanted, 1), max) }

    /// How far a picture of this scale can be moved without uncovering its frame.
    static func offset(_ wanted: CGSize, scale: CGFloat, in frame: CGSize) -> CGSize {
        let x = frame.width * (scale - 1) / 2, y = frame.height * (scale - 1) / 2
        return CGSize(width: Swift.min(Swift.max(wanted.width, -x), x), height: Swift.min(Swift.max(wanted.height, -y), y))
    }
}
