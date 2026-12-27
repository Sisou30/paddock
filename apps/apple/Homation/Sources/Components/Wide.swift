import SwiftUI

/// How the app fills its window. Only the width counts, never the device: an iPad window made narrow (Split View,
/// Slide Over, a small window) is laid out like the phone.
enum WindowSize {
    case phone, rail, sidebar
    init(width: CGFloat) { self = width >= 1000 ? .sidebar : width >= 700 ? .rail : .phone }
    var wide: Bool { self != .phone }
}

private struct WideKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// The page is beside a side bar rather than over a tab bar: there is room for more columns.
    var wide: Bool { get { self[WideKey.self] } set { self[WideKey.self] = newValue } }
}

private struct FullWidth: LayoutValueKey { static let defaultValue = false }
extension View {
    /// Inside `Columns`: takes the whole width instead of one column.
    func fullWidth() -> some View { layoutValue(key: FullWidth.self, value: true) }
}

extension Set where Element == PresentationDetent {
    /// A sheet opens half way up on a phone; on an iPad it floats in the middle of the window, whole at once.
    @MainActor static var page: Self { UIDevice.current.userInterfaceIdiom == .pad ? [.large] : [.medium, .large] }
}

/// The blocks of a page: one under the other on a phone, exactly like a leading `VStack`; in two or three columns when
/// there is room, each block going to the shortest column so far.
struct Columns: Layout {
    var spacing: CGFloat = 10
    var most = 3
    /// The width from which there are two columns.
    var two: CGFloat = 580

    private func count(_ width: CGFloat) -> Int { min(most, width >= 1000 ? 3 : width >= two ? 2 : 1) }

    private func frames(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], height: CGFloat) {
        let n = count(width)
        let column = (width - spacing * CGFloat(n - 1)) / CGFloat(n)
        var bottoms = [CGFloat](repeating: 0, count: n)   // where the next block of each column starts
        var frames: [CGRect] = []
        for s in subviews {
            if n == 1 || s[FullWidth.self] {
                let y = bottoms.max() ?? 0
                let h = s.sizeThatFits(.init(width: width, height: nil)).height
                frames.append(CGRect(x: 0, y: y, width: width, height: h))
                bottoms = .init(repeating: y + h + spacing, count: n)
            } else {
                // the leftmost of the columns that are as short, give or take a point
                let low = bottoms.min() ?? 0
                let i = bottoms.firstIndex { $0 <= low + 1 } ?? 0
                let h = s.sizeThatFits(.init(width: column, height: nil)).height
                frames.append(CGRect(x: CGFloat(i) * (column + spacing), y: bottoms[i], width: column, height: h))
                bottoms[i] += h + spacing
            }
        }
        return (frames, max(0, (bottoms.max() ?? 0) - (frames.isEmpty ? 0 : spacing)))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 360
        return CGSize(width: width, height: frames(width, subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (s, f) in zip(subviews, frames(bounds.width, subviews).frames) {
            // no height given, as when it was measured: one rounded down would shrink or cut a text
            s.place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY), proposal: .init(width: f.width, height: nil))
        }
    }
}

/// Every screen of the home, beside the page: names and icons, or icons alone when the window is narrower (`rail`).
/// The phone's tabs come first, then the others, so nothing is behind Plus. Command-1 to Command-9 open the first nine.
struct SideBar: View {
    @Environment(HomeStore.self) private var store
    @Environment(\.pal) private var pal
    @Binding var screen: Screen
    let rail: Bool
    @Namespace private var ns

    var body: some View {
        let first = store.phonePinned
        let more = PhoneBar.more(pinned: first)
        let list = VStack(alignment: rail ? .center : .leading, spacing: 4) {
                if !rail {
                    Text("Paddock").font(.m(20, .heavy)).foregroundStyle(pal.text)
                        .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
                }
                ForEach(Array(first.enumerated()), id: \.element) { i, s in item(s, i) }
                if !more.isEmpty {
                    Rectangle().fill(pal.line).frame(height: 1).padding(.horizontal, rail ? 10 : 14).padding(.vertical, 6)
                    ForEach(Array(more.enumerated()), id: \.element) { i, s in item(s, first.count + i) }
                }
            }
            .padding(8)
        // as tall as its icons, in the middle; it only scrolls in a window too low for them
        ViewThatFits(in: .vertical) {
            list.frame(maxHeight: rail ? nil : .infinity, alignment: .top)
            ScrollView { list }.scrollIndicators(.hidden)
        }
        .clipShape(shape)
        .floating(pal, pal.surface, in: shape, interactive: false)
        .frame(width: rail ? 72 : 232)
        .frame(maxHeight: .infinity)
        .padding(.leading, 16).padding(.vertical, 12)
        .sensoryFeedback(.selection, trigger: screen)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 30, style: .continuous) }

    @ViewBuilder private func item(_ s: Screen, _ index: Int) -> some View {
        let a = s == screen
        let button = Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { screen = s } } label: {
            HStack(spacing: 12) {
                Image(systemName: s.symbol).font(.system(size: 17, weight: .semibold)).frame(width: 26)
                if !rail { Text(s.title).font(.m(15, .bold)).lineLimit(1).minimumScaleFactor(0.85); Spacer(minLength: 0) }
            }
            .foregroundStyle(a ? pal.onAccent : pal.text2)
            .padding(.horizontal, rail ? 0 : 14)
            .frame(width: rail ? 56 : nil, height: 48).frame(maxWidth: rail ? nil : .infinity)
            .background { if a { Capsule().fill(pal.accent).matchedGeometryEffect(id: "pill", in: ns) } }
            .overlay(alignment: rail ? .topTrailing : .trailing) {
                if s == .cameras && !a && !store.personAlerts.isEmpty {
                    Circle().fill(pal.coral).frame(width: 8, height: 8).padding(rail ? 10 : 16)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.96))
        .hoverEffect(.highlight)
        .accessibilityLabel(s.title)
        .accessibilityAddTraits(a ? .isSelected : [])
        if index < 9 { button.keyboardShortcut(KeyEquivalent(Character("\(index + 1)"))) } else { button }
    }
}
