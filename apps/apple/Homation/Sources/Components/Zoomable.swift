import SwiftUI

/// Pinch to zoom, drag to move about the zoomed picture, double tap to see it whole again.
struct Zoomable: ViewModifier {
    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero
    /// what the running gesture started from
    @State private var from: CGFloat = 1
    @State private var moved: CGSize = .zero
    @State private var frame: CGSize = .zero

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .offset(offset)
            .background {
                GeometryReader { g in
                    Color.clear
                        .onAppear { frame = g.size }
                        // turned or resized: the whole picture again
                        .onChange(of: g.size) { _, new in frame = new; reset() }
                }
            }
            .contentShape(Rectangle())
            .clipped()
            // beside the video's own controls, which keep working
            .simultaneousGesture(MagnifyGesture()
                .onChanged { v in
                    scale = Zoom.scale(from * v.magnification)
                    offset = Zoom.offset(offset, scale: scale, in: frame)
                }
                .onEnded { _ in from = scale; moved = offset })
            // only when zoomed: otherwise a swipe still closes the sheet
            .highPriorityGesture(DragGesture()
                .onChanged { v in
                    offset = Zoom.offset(CGSize(width: moved.width + v.translation.width, height: moved.height + v.translation.height), scale: scale, in: frame)
                }
                .onEnded { _ in moved = offset }, including: scale > 1 ? .all : .subviews)
            .simultaneousGesture(TapGesture(count: 2).onEnded { withAnimation(.easeOut(duration: 0.2)) { reset() } })
    }

    private func reset() { scale = 1; from = 1; offset = .zero; moved = .zero }
}

extension View {
    func zoomable() -> some View { modifier(Zoomable()) }
}
