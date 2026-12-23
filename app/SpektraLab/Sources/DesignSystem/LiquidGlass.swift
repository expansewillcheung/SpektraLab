//  LiquidGlass.swift — the system's glass on the controls that float, and nowhere else (Will, 2026-12-22).
//
//  Will asked for the interface to move to Liquid Glass; until then the rule here was "no liquid glass effects"
//  (2026-10-27) and one plain blur on the Light Table (2026-10-26). What moved is the **functional layer**: the
//  window's bar, the browser's header, the Light Table's panels, a flow's bar, a page's or a sheet's actions.
//  The **content layer** keeps its opaque `Theme` grounds: the develop column, the sidebar's rows, cards, chips,
//  and the ground round the picture, which has to stay neutral for the colour on it to be judged.
//
//  - A place says it is glass once (`glassControls`), and the app's own controls in it (`CapsuleButton`,
//    `RoundButton`, `Disc`, `ControlCluster`) draw on glass. A control outside such a place is drawn as before.
//  - Never glass on glass: what stands on a glass panel (`glassPanel`) or in a cluster is a fill, or nothing.
//  - The API is macOS 26's and the app's floor is macOS 14: earlier systems draw exactly what they drew.
//  - Reduce Transparency, Increase Contrast, Reduce Motion and the system's Liquid Glass setting are the material's
//    own; the outline Show Borders asks of a custom control is drawn here.

import SwiftUI

/// What a control stands on, said by the place it is in.
enum ControlGround {
    /// The page: an opaque ground (`Theme.card`). The content layer, and every system before macOS 26.
    case solid
    /// Floating: the control is a piece of glass.
    case glass
    /// On a glass panel: a thin fill.
    case onGlass
    /// In a `ControlCluster`, whose one ground is behind them all: nothing of its own.
    case cluster
}

private struct ControlGroundKey: EnvironmentKey {
    static let defaultValue = ControlGround.solid
}

extension EnvironmentValues {
    var controlGround: ControlGround {
        get { self[ControlGroundKey.self] }
        set { self[ControlGroundKey.self] = newValue }
    }
}

enum LiquidGlass {
    /// Whether this system has the material (macOS 26).
    static var isAvailable: Bool {
        if #available(macOS 26.0, *) { return true }
        return false
    }

    /// A thin fill for a control on a glass panel.
    static let fill = Color.primary.opacity(0.1)

    /// A panel's glass. The panels lie over pictures and over the Light Table's white, with light words on them in
    /// Dark Mode: some of the panel's own colour is kept in the glass (the blur it replaces kept 0.38).
    @available(macOS 26.0, *)
    static var panel: Glass { .regular.tint(Theme.panel.opacity(0.38)) }
}

/// The ground of one control, in `shape`.
private struct ControlGroundModifier<S: Shape>: ViewModifier {
    let shape: S
    let lit: Color?
    let prominent: Color?
    let solid: Color
    let dim: Double
    @Environment(\.controlGround) private var ground
    @Environment(\.accessibilityShowButtonShapes) private var borders
    /// AppKit takes the tint off the glass of a window that is not the key one, and the words, chosen to stand on that
    /// tint, are lost on what is left. There the colour is a plain fill.
    @Environment(\.controlActiveState) private var window

    /// What is filled under the content: a lit control, and a prominent one in a window behind.
    private var under: Color? { lit ?? (window == .inactive ? prominent : nil) }

    /// The fill where the control is not glass itself.
    private var flat: Color {
        if let lit { return lit }
        if let prominent { return prominent }
        switch ground {
        case .solid, .glass: return solid
        case .onGlass: return LiquidGlass.fill
        case .cluster: return .clear
        }
    }

    @available(macOS 26.0, *)
    private var glass: Glass {
        // An opaque fill: the glass stands aside for it.
        if under != nil { return .identity }
        // Glass is not faded: a control that cannot be used keeps its glass and loses its colour.
        if let prominent { return .regular.tint(dim < 1 ? prominent.opacity(dim) : prominent).interactive(dim >= 1) }
        return .regular.interactive(dim >= 1)
    }

    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 26.0, *), ground == .glass {
            content
                .opacity(dim)
                .background { if let under { shape.fill(under) } }
                .glassEffect(glass, in: shape)
                .overlay {
                    if borders { shape.stroke(Color.primary.opacity(0.6), lineWidth: 1).allowsHitTesting(false) }
                }
        } else {
            content
                .background { shape.fill(flat) }
                .opacity(dim)
        }
    }
}

/// Neighbouring controls on one ground: one capsule of glass where the place is glass, one thin fill on a glass panel,
/// and elsewhere the separate controls they were, `spacing` apart.
struct ControlCluster<Content: View>: View {
    /// Between the controls where they stand apart, and where they share a ground.
    var spacing: CGFloat
    var joined: CGFloat = 0
    /// The shared ground's height; nil, the controls' own.
    var height: CGFloat? = nil
    @ViewBuilder var content: Content
    @Environment(\.controlGround) private var ground

    private var joins: Bool { LiquidGlass.isAvailable && (ground == .glass || ground == .onGlass) }

    var body: some View {
        if joins {
            HStack(spacing: joined) { content }
                .environment(\.controlGround, .cluster)
                .frame(height: height)
                .modifier(ClusterGround())
        } else {
            HStack(spacing: spacing) { content }
        }
    }
}

/// The cluster's one capsule. Its glass is not `interactive`: the buttons on it answer the pointer, not the capsule.
private struct ClusterGround: ViewModifier {
    @Environment(\.controlGround) private var ground
    @Environment(\.accessibilityShowButtonShapes) private var borders

    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 26.0, *), ground == .glass {
            content
                .glassEffect(.regular, in: Capsule())
                .overlay {
                    if borders { Capsule().stroke(Color.primary.opacity(0.6), lineWidth: 1).allowsHitTesting(false) }
                }
        } else {
            content.background { Capsule().fill(LiquidGlass.fill) }
        }
    }
}

private struct GlassControls: ViewModifier {
    let spacing: CGFloat
    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            // One container: glass cannot sample glass, so neighbours share what they sample.
            GlassEffectContainer(spacing: spacing) { content.environment(\.controlGround, .glass) }
        } else {
            content
        }
    }
}

private struct GlassPanel<S: Shape>: ViewModifier {
    let shape: S
    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
                .environment(\.controlGround, .onGlass)
                .glassEffect(LiquidGlass.panel, in: shape)
        } else {
            content
        }
    }
}

extension View {
    /// The app's controls in this view are glass (macOS 26). `spacing` is how near two of them come before they
    /// flow into one: less than the gap they are laid out with.
    func glassControls(spacing: CGFloat = 4) -> some View { modifier(GlassControls(spacing: spacing)) }

    /// A floating panel of glass behind this view, its controls thin fills on it (macOS 26). Before that the view
    /// has no ground from here: the caller draws the one it had.
    func glassPanel<S: Shape>(_ shape: S) -> some View { modifier(GlassPanel(shape: shape)) }

    /// A control's ground, as its place has it (`ControlGround`). `lit`: it is on, an opaque fill everywhere.
    /// `prominent`: the page's one action, tinted glass. `solid`: its fill on the page. `dim`: how much of it shows
    /// (pressed, or not usable); on glass only what is drawn on the glass is dimmed.
    func controlGround<S: Shape>(_ shape: S, lit: Color? = nil, prominent: Color? = nil, solid: Color = Theme.card,
                                 dim: Double = 1) -> some View {
        modifier(ControlGroundModifier(shape: shape, lit: lit, prominent: prominent, solid: solid, dim: dim))
    }
}
