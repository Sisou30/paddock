import SwiftUI

/// The microphone of the live view: round under the picture, a capsule among the camera's buttons sideways.
struct TalkButton: View {
    @Environment(\.pal) private var pal
    let talk: TalkSession
    let wide: Bool
    @State private var held = false

    private var on: Bool { talk.phase != .idle }
    private var half: Bool { talk.status?.mode == .half }
    private var icon: String { talk.denied ? "mic.slash.fill" : "mic.fill" }
    private var label: String {
        if talk.denied { return "Autoriser le micro" }
        if half { return on ? "Relâchez pour terminer" : "Maintenir pour parler" }
        return on ? "Arrêter de parler" : "Parler"
    }
    private var fill: Color { on ? pal.coral : talk.denied ? Color(hex: 0x332E29) : pal.accent }
    private var ink: Color { on || talk.denied ? .white : pal.onAccent }

    var body: some View {
        face
            .contentShape(Rectangle())
            // a press and a lift, which a Button does not tell apart
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in if !held { held = true; if half { talk.press() } } }
                .onEnded { _ in
                    held = false
                    if half { talk.release() } else if on { talk.stop() } else { talk.press() }
                })
            .onDisappear { if held { held = false; talk.release() } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            // VoiceOver cannot hold: a double tap starts, another stops
            .accessibilityAction { if on { talk.stop() } else { talk.press() } }
    }

    @ViewBuilder private var face: some View {
        if wide {
            HStack(spacing: 8) {
                Image(systemName: icon)
                // as wide as its longest label: a row that no longer fits would drop the button under the finger
                ZStack {
                    Text(half ? "Relâchez pour terminer" : "Arrêter de parler").hidden()
                    Text(label)
                }
                .font(.m(15, .bold)).lineLimit(1).fixedSize()
            }
            .foregroundStyle(ink).padding(.horizontal, 22).frame(height: 56)
            .background(fill, in: Capsule())
        } else {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 32, weight: .bold)).foregroundStyle(ink)
                    .frame(width: 86, height: 86).background(fill, in: Circle())
                    .padding(7).background(on ? pal.coral.opacity(0.3) : .clear, in: Circle())
                Text(label).font(.m(13, .bold)).foregroundStyle(.white)
            }
        }
    }
}
