//  WindowLayout.swift — the window's shape, as it stands, for the pages that read it.
//
//  Every Mac window is the column (WindowLayoutRule.swift): the picture and its filmstrip at one side,
//  one column of controls at the other. `WindowShape` is the root window's size as it stands; a page that
//  needs its own room (a sheet, a pane) measures that.

import SwiftUI

/// The root window's size, as it stands. Owned by `AppServices`, handed to every page and
/// sheet with the app's other objects (`appEnvironment`), set by `RootView` from its geometry.
@MainActor @Observable
final class WindowShape {
    private(set) var size: CGSize = .zero

    /// The window is now `size`.
    func follow(_ size: CGSize) {
        #if DEBUG
        let size = harnessSize ?? size
        #endif
        guard size != self.size else { return }
        self.size = size
        #if DEBUG
        NSLog("[window] size %@", String(describing: size))
        #endif
    }

    /// How far a top bar's leading content moves to clear the window's controls (close, minimise and tile at the leading corner); 0 where
    /// there are none — full screen. Measured by `MacWindow` from the window's own buttons, in the window's points.
    private(set) var controlsLeading: CGFloat = 0
    /// The controls' depth from the window's top, for a bar that cannot move sideways.
    private(set) var controlsTop: CGFloat = 0

    func followControls(leading: CGFloat, top: CGFloat) {
        if leading != controlsLeading { controlsLeading = leading }
        if top != controlsTop { controlsTop = top }
    }

    /// The window's own top safe area, in the points of a page drawn in the drawings' points: the title bar's strip,
    /// which holds the window's controls, and **0 in full screen**. The window's pages run under it (`RootView`), a
    /// cover is laid out below it. Nil until the window has been
    /// measured, so the first frame draws as it always did rather than jumping when the inset arrives.
    private(set) var safeTop: CGFloat?
    func followSafeTop(_ top: CGFloat) { if top != safeTop { safeTop = top } }

    #if DEBUG
    /// The snapshot harness's window, which is the window whatever the root measures inside it.
    var harnessSize: CGSize? {
        didSet { if let harnessSize { follow(harnessSize) } }
    }
    #endif
}

extension View {
    /// The root's: follows the window's size into `shape`.
    func followsWindow(_ shape: WindowShape) -> some View {
        modifier(FollowsWindow(shape: shape))
        #if DEBUG
        // `log show … "[window]"`: what the window gives the app.
        .onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { i in
            NSLog("[window] size %@ safe area top %.1f leading %.1f bottom %.1f trailing %.1f",
                  String(describing: shape.size), i.top, i.leading, i.bottom, i.trailing)
        }
        #endif
    }
}

/// The window measured in the page's points — the window's size over their interface scale (InterfaceScale.swift) — so a page and the shape
/// agree on its room (at 150 % the room of a window 1/1.5 the size).
private struct FollowsWindow: ViewModifier {
    let shape: WindowShape
    @AppStorage(InterfaceScale.key) private var scale = InterfaceScale.standard.rawValue
    @State private var whole: CGSize = .zero
    /// The window's top inset as the window gives it (0 in full screen), kept so a change of interface scale re-divides it as it re-divides `whole`.
    @State private var top: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGSize.self) { proxy in
                // The whole window, safe areas included: the layout is the window's, not the page's.
                let i = proxy.safeAreaInsets
                return CGSize(width: proxy.size.width + i.leading + i.trailing,
                              height: proxy.size.height + i.top + i.bottom)
            } action: { whole = $0; follow() }
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { top = $0; followSafeTop() }
            .onChange(of: scale) { _, _ in follow(); followSafeTop() }
    }

    private var factor: CGFloat { (InterfaceScale(rawValue: scale) ?? .standard).factor(.padPoints) }

    private func follow() {
        let f = factor
        shape.follow(f == 1 ? whole : CGSize(width: whole.width / f, height: whole.height / f))
    }

    /// The inset in the page's own points.
    private func followSafeTop() {
        let f = factor
        shape.followSafeTop(f == 1 ? top : top / f)
    }
}

extension View {
    /// A top bar that may sit at the window's top leading corner: when it does, and the window has
    /// controls there, its content moves clear of them — sideways (`.leading`, as the system's own
    /// toolbars do) or down (`.down`, for a page whose top is a title). A bar anywhere else, or a
    /// window without controls, is left exactly as it was.
    func clearsWindowControls(_ way: WindowControlsWay = .leading) -> some View { modifier(ClearsWindowControls(way: way)) }
}

enum WindowControlsWay { case leading, down }

private struct ClearsWindowControls: ViewModifier {
    @Environment(WindowShape.self) private var window
    /// The page's interface scale (InterfaceScale.swift): the controls and `place` are in the window's
    /// points, the padding in the page's.
    @Environment(\.interfaceFactor) private var factor
    let way: WindowControlsWay
    /// Where the bar is in the window, padding included (its leading and top edges do not move with it).
    @State private var place: CGRect = .zero

    private var overlaps: Bool {
        window.controlsLeading > 0 && place.minX < window.controlsLeading && place.minY < max(window.controlsTop, 1)
    }

    func body(content: Content) -> some View {
        content
            .padding(.leading, way == .leading && overlaps ? (window.controlsLeading - max(0, place.minX)) / factor : 0)
            .padding(.top, way == .down && overlaps ? (window.controlsTop - max(0, place.minY)) / factor : 0)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place = $0 }
            .animation(.easeOut(duration: 0.2), value: overlaps)
    }
}
