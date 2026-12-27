import SwiftUI
import UIKit

/// The finger sliding sideways over a tile: a light's brightness, a shutter's position. A SwiftUI drag on a tile keeps
/// the page from scrolling when the finger goes up or down from it; this one only starts sideways, and leaves the rest.
extension View {
    /// `changed`: where the finger is, from 0 (left edge) to 1 (right edge). `ended`: lifted.
    func slideAcross(enabled: Bool, changed: @escaping (Double) -> Void, ended: @escaping () -> Void) -> some View {
        modifier(SlideAcross(enabled: enabled, changed: changed, ended: ended))
    }
}

private struct SlideAcross: ViewModifier {
    let enabled: Bool
    let changed: (Double) -> Void
    let ended: () -> Void
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        Group {
            if #available(iOS 18.0, *) {
                content.gesture(SidewaysPan(enabled: enabled, changed: { send($0) }, ended: ended))
            } else {
                content.simultaneousGesture(DragGesture(minimumDistance: 12)
                    .onChanged { v in if enabled, abs(v.translation.width) > abs(v.translation.height) { send(v.location.x) } }
                    .onEnded { _ in ended() })
            }
        }
        .background { GeometryReader { g in Color.clear.onAppear { width = g.size.width }.onChange(of: g.size.width) { _, w in width = w } } }
    }

    private func send(_ x: CGFloat) { if width > 0 { changed(max(0, min(1, Double(x / width)))) } }
}

@available(iOS 18.0, *)
private struct SidewaysPan: UIGestureRecognizerRepresentable {
    let enabled: Bool
    let changed: (CGFloat) -> Void
    let ended: () -> Void

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let g = UIPanGestureRecognizer()
        g.maximumNumberOfTouches = 1
        g.delegate = context.coordinator
        g.isEnabled = enabled
        return g
    }
    func updateUIGestureRecognizer(_ g: UIPanGestureRecognizer, context: Context) { if g.isEnabled != enabled { g.isEnabled = enabled } }

    func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) {
        switch g.state {
        case .began, .changed: changed(context.converter.localLocation.x)
        case .ended, .cancelled: ended()
        default: break
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: pan.view), t = pan.translation(in: pan.view)
            return abs(t.x) + abs(v.x) / 100 > abs(t.y) + abs(v.y) / 100
        }
    }
}

/// For a button on such a tile: it answers a still press only. An ordinary button also fires at the end of a slide that
/// began on it and stayed near.
struct TapStyle: PrimitiveButtonStyle {
    var scale: CGFloat = 0.9
    func makeBody(configuration: Configuration) -> some View { Pressed(configuration: configuration, scale: scale) }

    private struct Pressed: View {
        let configuration: Configuration
        let scale: CGFloat
        @State private var down = false

        var body: some View {
            Group {
                if #available(iOS 18.0, *) { label.gesture(StillTap { press() }) } else { label.onTapGesture { press() } }
            }
            .accessibilityAction { configuration.trigger() }
        }
        private var label: some View {
            configuration.label.contentShape(Rectangle()).scaleEffect(down ? scale : 1)
        }
        private func press() {
            configuration.trigger()
            withAnimation(.easeOut(duration: 0.08)) { down = true }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6).delay(0.1)) { down = false }
        }
    }
}

@available(iOS 18.0, *)
private struct StillTap: UIGestureRecognizerRepresentable {
    let action: () -> Void
    func makeUIGestureRecognizer(context: Context) -> UITapGestureRecognizer { UITapGestureRecognizer() }
    func handleUIGestureRecognizerAction(_ g: UITapGestureRecognizer, context: Context) { if g.state == .ended { action() } }
}
