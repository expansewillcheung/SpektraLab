//  MacPointer.swift — the window, the pointer and the keys, as every part of the app that reads AppKit's events
//  reads them.
//
//  A page is drawn through a scale (`interfaceScaled`), so an `NSView` inside one may not know its own place: its
//  `convert(_:from:)` is AppKit's and the scale is SwiftUI's. The place is therefore SwiftUI's to say (`WindowPlace`:
//  the view's frame in the window, and the factor it is drawn at), and an event's point goes through it.

import AppKit
import SwiftUI

@MainActor
enum MacPointer {
    /// The app's one main window: the window a SwiftUI page is in, never a panel, a sheet or a popover.
    static weak var mainWindow: NSWindow?

    /// The keys held as the event being handled was made, else those held now.
    static var modifiers: NSEvent.ModifierFlags {
        let keep: NSEvent.ModifierFlags = [.capsLock, .shift, .control, .option, .command, .numericPad]
        return (NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags).intersection(keep)
    }

    /// Where an event is in its window's content, y down from the top: SwiftUI's `.global`, in window points.
    static func place(of event: NSEvent) -> CGPoint? {
        guard let content = event.window?.contentView else { return nil }
        return flipped(event.locationInWindow, in: content)
    }

    /// Where the pointer is now in `window`'s content, y down from the top.
    static func place(in window: NSWindow) -> CGPoint? {
        guard let content = window.contentView else { return nil }
        return flipped(window.mouseLocationOutsideOfEventStream, in: content)
    }

    private static func flipped(_ p: NSPoint, in content: NSView) -> CGPoint {
        let q = content.convert(p, from: nil)
        return content.isFlipped ? q : CGPoint(x: q.x, y: content.bounds.height - q.y)
    }
}

/// A view's place in its window, kept by `windowPlace`: read when an event comes, never drawn from.
@MainActor
final class WindowPlace {
    /// In the window's points (SwiftUI's `.global`).
    fileprivate(set) var frame: CGRect = .null
    /// Window points per point of the view (`\.interfaceFactor`).
    fileprivate(set) var factor: CGFloat = 1
    fileprivate(set) var coverLevel = 0
    /// Set by the `NSView` behind the view.
    fileprivate(set) weak var window: NSWindow?

    /// A window point in the view's own points.
    func local(_ p: CGPoint) -> CGPoint {
        CGPoint(x: (p.x - frame.minX) / max(factor, 0.01), y: (p.y - frame.minY) / max(factor, 0.01))
    }
    /// Whether the view is on the screen at `p` with no cover over it.
    func takes(_ p: CGPoint) -> Bool {
        window != nil && window?.attachedSheet == nil && coverLevel == WindowCovers.shared.stack.count && frame.contains(p)
    }
}

extension View {
    /// Keeps `place` this view's place in its window.
    func windowPlace(_ place: WindowPlace) -> some View { modifier(KeepsWindowPlace(place: place)) }

    /// Calls `found` with the window this view is in, as it enters it and as it leaves (nil).
    func onWindow(_ found: @escaping @MainActor (NSWindow?) -> Void) -> some View { background(WindowFinder(found: found)) }
}

private struct KeepsWindowPlace: ViewModifier {
    let place: WindowPlace
    @Environment(\.interfaceFactor) private var factor
    @Environment(\.coverLevel) private var level

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place.frame = $0 }
            .onChange(of: factor, initial: true) { _, f in place.factor = f }
            .onChange(of: level, initial: true) { _, l in place.coverLevel = l }
            .onWindow { place.window = $0 }
    }
}

private struct WindowFinder: NSViewRepresentable {
    let found: @MainActor (NSWindow?) -> Void

    func makeNSView(context: Context) -> Finder { let v = Finder(); v.found = found; return v }
    func updateNSView(_ view: Finder, context: Context) { view.found = found }

    final class Finder: NSView {
        var found: (@MainActor (NSWindow?) -> Void)?
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); found?(window) }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
