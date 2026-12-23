//  MacScrollZoom.swift — a mouse's wheel and a trackpad's two-finger scroll, on a picture.
//
//  The owner, 2026-10-23: "the frame view is not made for a mouse/trackpad: scroll to zoom
//  in/out does not work." SwiftUI has no scroll-wheel input on macOS 14, so the scroll is read where
//  AppKit has it whole: one local monitor of the app's scroll events
//  (`NSEvent.addLocalMonitorForEvents`), each event with its scroll phase, its momentum phase and its
//  precise or line delta. A **scroll session** runs from the first event to the end of its
//  momentum (or to 0.1 s after its scroll phase ends with no momentum after it, or 0.2 s after
//  the last of a plain wheel's clicks, which have no phases; momentum with no scroll phase
//  before it starts a session of its own; 0.5 s after any other event whose end never comes, and at
//  a new gesture's start, 2026-11-05), and goes to the one registered
//  view under the pointer — the event's own place in its window, against the view's (`WindowPlace`) —
//  where nothing is presented over it and no other scroll view is on top (the side panel keeps
//  its own scrolling: the monitor consumes only what a strip in the column takes, `MacWheelRow.swift`).
//
//  The view tells its owner the session's vertical travel since it began, in the window's
//  points (a line of a plain wheel is 24 of them), and where the pointer is in the view's own
//  space; the owner turns it into a zoom (`DevelopCanvas`, the crop page, the film-edge flow,
//  the Light Table). A trackpad's pinch is not a scroll: it stays the window's pinch.

import SwiftUI
import AppKit

struct MacScrollZoom: NSViewRepresentable {
    enum Phase { case began, changed, ended }
    /// Where this view is in its window (`windowPlace`).
    let place: WindowPlace
    /// (phase, vertical travel since it began in points — positive is a wheel rolled away
    /// from the user, or two fingers pushed up with "natural" scrolling off —, the pointer).
    var onScroll: (Phase, CGFloat, CGPoint) -> Void

    func makeNSView(context: Context) -> Probe {
        let v = Probe()
        v.place = place
        v.onScroll = onScroll
        return v
    }

    func updateNSView(_ v: Probe, context: Context) { v.onScroll = onScroll }

    static func dismantleNSView(_ v: Probe, coordinator: ()) { v.detach() }

    /// Never hit: the monitor does the work.
    final class Probe: NSView {
        var place: WindowPlace?
        var onScroll: ((Phase, CGFloat, CGPoint) -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            detach()
            guard window != nil, let place else { return }
            MacScrollMonitor.shared.install()
            MacScrollMonitor.shared.register(self, place: place) { [weak self] phase, dy, p in self?.onScroll?(phase, dy, p) }
        }

        func detach() { MacScrollMonitor.shared.unregister(self) }
    }
}

/// The app's scroll events, whole: see the head of the file. One per app, on the main thread.
@MainActor
final class MacScrollMonitor {
    static let shared = MacScrollMonitor()

    typealias Handler = (MacScrollZoom.Phase, CGFloat, CGPoint) -> Void
    struct Entry {
        weak var view: NSView?
        /// Where SwiftUI has the view, for one on a page; nil for one that stands in the window's own points.
        weak var place: WindowPlace?
        /// The view's window; a point of it (y down) in the view's own points; whether the view takes that point.
        let window: () -> NSWindow?
        let local: (CGPoint) -> CGPoint
        let accepts: (CGPoint) -> Bool
        let handler: Handler
    }
    fileprivate(set) var entries: [Entry] = []
    private var monitor: Any?
    /// The pointer as the last scroll event had it: its window, and the place in it (y down).
    fileprivate weak var pointerWindow: NSWindow?
    fileprivate var pointer: CGPoint?

    /// The session under way: its view, its travel, and whether it has begun for the view.
    private struct Session {
        let entry: Entry
        let window: NSWindow
        var travel: CGFloat = 0
        var momentum = false
    }
    private var session: Session?
    private var ending: DispatchWorkItem?
    private var lastPhaseEnd = Date.distantPast

    /// A line of a wheel with no precise deltas, in window points: one click is about ×1.15.
    static let pointsPerLine: CGFloat = 24

    /// The monitor, made once.
    @discardableResult func install() -> Bool {
        if monitor != nil { return true }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            // Never consumed, so a scroll view under the pointer still scrolls — but for a strip moved by it
            // (`MacNestedScrolls`), whose column must not scroll with it.
            let taken = MainActor.assumeIsolated { MacScrollMonitor.shared.scrolled(event) }
            return taken ? nil : event
        }
        return monitor != nil
    }

    /// A view on a page, its place SwiftUI's (`windowPlace`): it takes a scroll wherever it is under the pointer.
    func register(_ view: NSView, place: WindowPlace, handler: @escaping Handler) {
        add(Entry(view: view, place: place, window: { [weak place] in place?.window }, local: { [weak place] p in place?.local(p) ?? p },
                  accepts: { [weak view, weak place] p in
                      guard let view, let place, place.takes(p), !Self.unseen(view), let window = place.window else { return false }
                      // Another scroll view drawn over this point in the same window (a card, a list) takes it.
                      if let scroll = Self.scrollView(at: p, in: window), !scroll.isDescendant(of: view), !view.isDescendant(of: scroll) { return false }
                      return true
                  }, handler: handler))
    }

    /// A view that stands in the window's own points, under no interface scale (the Light Table's): `accepts` and
    /// `handler` are told the pointer in the view's own points.
    func register(_ view: NSView, accepts: @escaping (CGPoint) -> Bool, handler: @escaping Handler) {
        let local: (CGPoint) -> CGPoint = { [weak view] p in
            guard let view, let content = view.window?.contentView else { return p }
            return view.convert(Self.contentPoint(p, in: content), from: content)
        }
        add(Entry(view: view, place: nil, window: { [weak view] in view?.window }, local: local, accepts: { accepts(local($0)) }, handler: handler))
    }

    private func add(_ entry: Entry) {
        entries.removeAll { $0.view == nil || $0.view === entry.view }
        entries.append(entry)
    }

    func unregister(_ view: NSView) {
        entries.removeAll { $0.view == nil || $0.view === view }
        if let s = session, s.entry.view == nil || s.entry.view === view { session = nil; ending?.cancel() }
    }

    /// Whether a strip or its column took the event, from over a strip that scrolls up and down inside it
    /// (`MacNestedScrolls`): it is then theirs alone.
    private func scrolled(_ event: NSEvent) -> Bool {
        // An event posted to the process carries no window: the pointer stays where it was put (`debugAim`).
        if let window = event.window, let at = MacPointer.place(of: event) { pointerWindow = window; pointer = at }
        if let window = pointerWindow, let at = pointer, MacNestedScrolls.shared.take(event, window: window, at: at) { return true }

        let phase = event.phase, momentum = event.momentumPhase, delta = event.scrollingDeltaY
        let precise = event.hasPreciseScrollingDeltas
        let step = precise ? delta : delta * Self.pointsPerLine
        #if DEBUG
        if MacScrollZoom.logs {
            NSLog("macscroll event phase %lu momentum %lu delta %.2f precise %d -> %.1f", phase.rawValue, momentum.rawValue, delta, precise ? 1 : 0, step)
        }
        #endif
        if phase == .mayBegin { return false }                      // fingers resting on a trackpad: nothing yet

        if phase == .ended || phase == .cancelled { lastPhaseEnd = Date() }
        // A new gesture while the last is still open (its end never came): the last is ended first.
        if session != nil, phase == .began { finish() }
        if session == nil {
            // A momentum tail of a scroll that began elsewhere (over the side panel, or given away)
            // starts nothing; momentum with no scroll before it (a mouse's smooth scrolling) does.
            let tail = !momentum.isEmpty && (momentum != .began || Date().timeIntervalSince(lastPhaseEnd) < 0.3)
            guard !tail, step != 0 || phase == .began, let s = begin() else { return false }
            session = s
            session?.travel = step
            deliver(.began)
        } else {
            session?.travel += step
            if !momentum.isEmpty { session?.momentum = true }
            if step != 0 { deliver(.changed) }
        }

        ending?.cancel()
        if momentum == .ended || momentum == .cancelled || phase == .cancelled {
            finish()
        } else if phase == .ended {
            schedule(after: 0.1)                                    // momentum may follow
        } else if phase.isEmpty && momentum.isEmpty {
            schedule(after: 0.2)                                    // a plain wheel: no phases, ends when it rests
        } else {
            // A stream whose end never comes (a smooth-scrolling mouse utility, an event lost): it ends when
            // it rests (2026-11-05: measured, the picture stayed unsettled below fit and would not pan).
            schedule(after: 0.5)
        }
        return false
    }

    private func begin() -> Session? {
        guard let window = pointerWindow, let at = pointer else { return nil }
        entries.removeAll { $0.view == nil }
        for entry in entries.reversed() where entry.window() === window {
            if entry.accepts(at) { return Session(entry: entry, window: window) }
        }
        return nil
    }

    private func deliver(_ phase: MacScrollZoom.Phase) {
        guard let s = session, s.entry.view != nil else { session = nil; return }
        // A wheel turned on as the pointer leaves for another window keeps the place it began at.
        guard let at = pointer else { return }
        s.entry.handler(phase, s.travel, s.entry.local(at))
    }

    private func schedule(after seconds: Double) {
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.finish() } }
        ending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func finish() {
        ending?.cancel(); ending = nil
        guard session != nil else { return }
        deliver(.ended)
        session = nil
    }

    // MARK: the window under a point

    /// Whether `view` is hidden, or stands in something hidden or faded away.
    static func unseen(_ view: NSView) -> Bool {
        if view.isHiddenOrHasHiddenAncestor { return true }
        var v: NSView? = view
        while let u = v { if u.alphaValue < 0.01 { return true }; v = u.superview }
        return false
    }

    /// The innermost scroll view AppKit finds at `p` (y down) of `window`'s content.
    static func scrollView(at p: CGPoint, in window: NSWindow) -> NSScrollView? {
        guard let content = window.contentView else { return nil }
        let at = contentPoint(p, in: content)
        guard let hit = content.hitTest(content.superview.map { content.convert(at, to: $0) } ?? at) else { return nil }
        return (hit as? NSScrollView) ?? hit.enclosingScrollView
    }

    /// A point of the window's content with y down, in the content view's own coordinates.
    private static func contentPoint(_ p: CGPoint, in content: NSView) -> CGPoint {
        content.isFlipped ? p : CGPoint(x: p.x, y: content.bounds.height - p.y)
    }
}

#if DEBUG
extension MacScrollMonitor {
    /// `--mac-drive`'s `pointer.picture`: the scroll's pointer put at the middle of the picture that takes a
    /// scroll (the last registered view that is shown), for events posted to the process, which carry no
    /// window.
    func debugAimAtPicture() {
        for entry in entries.reversed() {
            guard let view = entry.view, let window = entry.window(), let content = window.contentView else { continue }
            let frame = entry.place?.frame ?? { () -> CGRect in
                let r = view.convert(view.bounds, to: content)
                return content.isFlipped ? r : CGRect(x: r.minX, y: content.bounds.height - r.maxY, width: r.width, height: r.height)
            }()
            let mid = CGPoint(x: frame.midX, y: frame.midY)
            guard entry.accepts(mid) else { continue }
            debugAim(at: mid, in: window)
            return
        }
        NSLog("macscroll aim: no picture takes a scroll")
    }

    /// The scroll's pointer at `p` in `window`'s points (y down).
    func debugAim(at p: CGPoint, in window: NSWindow) {
        pointer = p
        pointerWindow = window
        NSLog("macscroll aim %.0f,%.0f", p.x, p.y)
    }
}

extension MacScrollZoom {
    /// `--log-scroll`: every scroll event a picture takes, and the zoom it made, in the log (checks only).
    static let logs = CommandLine.arguments.contains("--log-scroll")
}
#endif

private struct ScrollZooms: ViewModifier {
    let onScroll: (MacScrollZoom.Phase, CGFloat, CGPoint) -> Void
    @State private var place = WindowPlace()

    func body(content: Content) -> some View {
        content.background(MacScrollZoom(place: place, onScroll: onScroll)).windowPlace(place)
    }
}

extension View {
    /// A wheel or a two-finger scroll over this view, as `MacScrollZoom` tells it.
    func macScrollZoom(_ onScroll: @escaping (MacScrollZoom.Phase, CGFloat, CGPoint) -> Void) -> some View {
        modifier(ScrollZooms(onScroll: onScroll))
    }
}
