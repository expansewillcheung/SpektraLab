//  MacLightTablePanel.swift — the ground the Mac Light Table's floating controls stand on (2026-10-26).
//
//  The owner: "loupe is the only page that could have the appearance of all control assets floating over the
//  base canvas, with rounded rectangle style, and simple Gaussian blur with clear rounded rectangle boundaries."
//
//  Since 2026-12-22 the panels are Liquid Glass (Will asked for it, over the rule of 2026-10-26 that kept glass out):
//  `glassPanel`, with the controls on them thin fills. The blur below is what macOS 14 and 15 draw: a plain blur of
//  the table behind it, a dark tint, a 1 px boundary and continuous corners; with Reduce Transparency on, an opaque
//  `Theme.panel` with the same boundary and corners (the glass does that itself).

import SwiftUI
import AppKit

/// A floating panel's ground: the table behind it blurred and tinted, a clear boundary, rounded corners.
/// The panel swallows its own clicks (the blur is a view that takes them; the opaque fill is hit-tested).
private struct MacPanelGround: View {
    let radius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            if opaque {
                shape.fill(Theme.panel)
            } else {
                MacTableBlur(dark: scheme != .light).clipShape(shape)
                shape.fill(Theme.panel.opacity(0.38))
            }
        }
        // One device pixel.
        .overlay(shape.strokeBorder(scheme == .light ? Color.black.opacity(0.12) : Color.white.opacity(0.14),
                                    lineWidth: 1 / max(1, displayScale)))
        .contentShape(shape)
    }
}

/// The blur of what is behind it in the window (`NSVisualEffectView`), dark or light as the page is, whether or not the
/// window is in front.
private struct MacTableBlur: NSViewRepresentable {
    let dark: Bool
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .withinWindow
        v.state = .active
        v.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        return v
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    }
}

/// The panels' contents drawn in the develop page's points (`InterfaceScale`, `.padPoints`), so the discs are
/// the develop bar's size at every interface scale while the Light Table page itself is not scaled: laid out
/// in `1/factor` of the room it is offered and drawn `factor` times larger, crisp. The ground goes outside it
/// (`floatingPanel`), so the glass, or the blur, is never under a transform.
struct MacDevelopPoints<Content: View>: View {
    let factor: CGFloat
    @ViewBuilder var content: Content
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        MacScaledLayout(factor: factor) {
            content
                .environment(\.interfaceFactor, factor)
                .environment(\.displayScale, displayScale * factor)
                .scaleEffect(factor, anchor: .topLeading)
        }
    }
}

/// Offers its one child `1/factor` of the room and reports `factor` times the child's size; the child is placed
/// at the top leading corner at its own size and scaled up from there (`MacDevelopPoints`).
private struct MacScaledLayout: Layout {
    let factor: CGFloat

    private func down(_ p: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: p.width.map { $0 / factor }, height: p.height.map { $0 / factor })
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let s = child.sizeThatFits(down(proposal))
        return CGSize(width: s.width * factor, height: s.height * factor)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width / factor, height: bounds.height / factor))
    }
}

extension View {
    /// This view on a floating panel (`MacPanelGround`), in develop points: the Light Table's only.
    func floatingPanel(factor: CGFloat, radius: CGFloat = MacLightTableFloat.radius) -> some View {
        MacDevelopPoints(factor: factor) { self }
            .macPanelGround(radius: radius * factor)
    }

    /// The panel's ground alone: glass, or the blur before macOS 26. The panel swallows its own clicks either way.
    @ViewBuilder func macPanelGround(radius: CGFloat) -> some View {
        if LiquidGlass.isAvailable {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            background { Color.clear.contentShape(shape).onTapGesture {} }
                .glassPanel(shape)
        } else {
            background(MacPanelGround(radius: radius))
        }
    }
}
