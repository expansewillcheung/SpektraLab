//  MacWheelRow.swift — the wheel and the trackpad over the strips of cards in Develop's column.
//
//  **A row that scrolls sideways** (`StockPreviewRow`) is the system's: a `ScrollView(.horizontal)` takes a sideways
//  scroll, momentum and all, and hands an up-or-down one on to the column (the owner, 2026-11-05: up and down are the
//  column's, always). It was moved by hand while the app was a Catalyst one, whose scroll views saw no momentum.
//
//  **A strip that scrolls up and down inside the column** (`StockGrid`) is decided and moved here: see below.

import SwiftUI
import AppKit

extension View {
    /// On a row that scrolls sideways (`StockPreviewRow`): a check can put the scroll's pointer on it (`pointer.row`).
    func macWheelScrollsRow() -> some View {
        #if DEBUG
        modifier(AimedRow())
        #else
        self
        #endif
    }
}

#if DEBUG
private struct AimedRow: ViewModifier {
    @State private var place = WindowPlace()
    func body(content: Content) -> some View {
        content.windowPlace(place)
            .onAppear { MacWheelRows.shared.places.append(place) }
            .onDisappear { MacWheelRows.shared.places.removeAll { $0 === place } }
    }
}

/// The card rows on screen, for `--mac-drive`.
@MainActor
final class MacWheelRows {
    static let shared = MacWheelRows()
    fileprivate var places: [WindowPlace] = []

    /// `--mac-drive`'s `pointer.row`: the scroll's pointer on the first card row shown.
    func debugAimAtRow() {
        for place in places {
            guard let window = place.window, !place.frame.isNull else { continue }
            MacScrollMonitor.shared.debugAim(at: CGPoint(x: place.frame.midX, y: place.frame.midY), in: window)
            return
        }
        NSLog("macscroll aim: no row")
    }
}
#endif

// MARK: - a strip that scrolls up and down inside the column

//  Develop's Film and Paper strips are grids since 2026-11-16 (`StockGridPanel.swift`): each scrolls its own cards up
//  and down, inside the column, which scrolls the whole panel up and down too.
//
//  **Every gesture that begins over a strip is decided here and moved by hand**, start to end (round 4, the owner's
//  third hand test, 2026-11-16: "sometimes they fail"; scroll views left to pass a scroll between them cut rows and
//  stuck at a strip's foot):
//
//  - **Where it begins**: the strip whose window the pointer is in, by its place on the window — its cards, the gaps
//    between them, its margins and the maker's name held at its top alike (no dead zones) — with nothing presented
//    over it. The pointer is the event's own place in the window, not the last hover.
//  - **What it moves**: its first up-or-down movement decides, and keeps, the gesture's: the strip where it can still
//    go that way, else the column. A gesture never changes hands: a strip that reaches its foot inside one stops there
//    (a scroll view in a scroll view on the Mac), and the next gesture goes on to the column.
//  - **A gesture** is a trackpad's from its begun phase to the end of its momentum; momentum with no phase before it
//    (a smooth-scrolling mouse utility) is one too; a plain wheel's clicks are one while they come less than 0.3 s apart.
//  - **Its end leaves the strip at a row's rest** (`StockGridLayout.rest`): straight under its maker's name, or the
//    strip's foot — the nearest, eased there.
//  - A gesture that begins over anything else is the system's: the column's own, even as a strip comes under the
//    pointer while it scrolls.
//
//  The strip's own scroll indicator is drawn here too, at the panel's **left** edge (the owner: "both film and paper
//  will have their bar moved to the left side of the panel"), so it is not taken for the column's on the right.

extension View {
    /// Put on the content of a scroll view that scrolls up and down inside another that does (`StockGrid`), which is
    /// itself `windowPlace(place)`: the strip's window on the page.
    /// `rests`: where the strip may come to rest, for a window that tall (its rows' rests and its foot).
    func macScrollPassesToColumn(_ place: WindowPlace, rests: @escaping (Double) -> [Double] = { _ in [] }) -> some View {
        background(MacNestedScroll(place: place, rests: rests))
    }
}

private struct MacNestedScroll: NSViewRepresentable {
    let place: WindowPlace
    var rests: (Double) -> [Double]
    func makeNSView(context: Context) -> MacNestedScrolls.Probe {
        let v = MacNestedScrolls.Probe()
        v.place = place
        v.rests = rests
        return v
    }
    func updateNSView(_ v: MacNestedScrolls.Probe, context: Context) { v.rests = rests }
    static func dismantleNSView(_ v: MacNestedScrolls.Probe, coordinator: ()) {
        MacNestedScrolls.shared.unregister(v)
        v.letGo()
    }
}

/// Every such strip on screen, and the gesture under way. Asked by `MacScrollMonitor` before a picture is.
@MainActor
final class MacNestedScrolls {
    static let shared = MacNestedScrolls()

    /// The strip's marker in its scroll view's content: it finds the strip's scroll view and the column's over it, and
    /// keeps the strip's indicator.
    final class Probe: NSView {
        var place: WindowPlace?
        var rests: (Double) -> [Double] = { _ in [] }
        private(set) var indicator: StripIndicator?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { MacNestedScrolls.shared.unregister(self); letGo(); return }
            MacScrollMonitor.shared.install()
            MacNestedScrolls.shared.register(self)
            if let scroll = scrollView {
                if indicator?.scroll !== scroll { indicator?.detach(); indicator = StripIndicator(scroll) }
                indicator?.flash()
            }
        }
        func letGo() { indicator?.detach(); indicator = nil }

        var scrollView: NSScrollView? { enclosingScrollView }
        var column: NSScrollView? { scrollView?.enclosingScrollView }
    }

    struct Weak { weak var probe: Probe? }
    private(set) var probes: [Weak] = []

    /// The gesture under way: begun over a strip and not yet moved up or down, the strip's, the column's; or begun
    /// elsewhere (the system's, to its end).
    private enum Owner { case pending, strip, column, elsewhere }
    private struct Gesture {
        var probe: Weak?
        var owner: Owner
        var wheel: Bool
        var last = Date()
    }
    private var gesture: Gesture?
    private var lastPhaseEnd = Date.distantPast
    private var ending: DispatchWorkItem?
    /// Where an animated wheel step is going, so the next click adds to it rather than to a strip in motion.
    private var aim: (view: ObjectIdentifier, y: CGFloat, at: Date)?

    /// A line of a wheel with no precise deltas, in the window's points.
    static let pointsPerLine: CGFloat = 31
    /// A plain wheel's clicks less than this apart are one gesture.
    static let wheelGap: TimeInterval = 0.3

    func register(_ p: Probe) {
        probes.removeAll { $0.probe == nil || $0.probe === p }
        probes.append(Weak(probe: p))
    }
    func unregister(_ p: Probe) { probes.removeAll { $0.probe == nil || $0.probe === p } }

    /// Whether `scroll` can still follow a scroll of `dy` (AppKit's: positive shows what is above).
    static func follows(_ scroll: NSScrollView, dy: CGFloat) -> Bool {
        let now = scroll.contentView.bounds.origin.y
        return abs(held(now + (dy > 0 ? -1 : 1), in: scroll) - now) > 0.5
    }

    /// Whether the event was taken (a strip's or the column's, moved here, and consumed). `at`: the pointer in
    /// `window`'s points, y down.
    func take(_ event: NSEvent, window: NSWindow, at: CGPoint) -> Bool {
        guard !probes.isEmpty else { return false }
        let phase = event.phase, momentum = event.momentumPhase
        if phase == .mayBegin { return false }
        let dy = event.scrollingDeltaY, precise = event.hasPreciseScrollingDeltas
        let plain = phase.isEmpty && momentum.isEmpty
        let now = Date()

        // A gesture starts: a trackpad's begun phase; momentum with no phase before it; a wheel's click after a rest.
        let starts = phase == .began
            || (phase.isEmpty && momentum == .began && now.timeIntervalSince(lastPhaseEnd) >= 0.3)
            || (plain && (gesture.map { !$0.wheel || now.timeIntervalSince($0.last) >= Self.wheelGap } ?? true))
        if starts {
            if let g = gesture, g.owner == .strip { settle(g) }
            gesture = probe(in: window, at: at).map { Gesture(probe: Weak(probe: $0), owner: .pending, wheel: plain) }
                ?? Gesture(probe: nil, owner: .elsewhere, wheel: plain)
        }
        if phase == .ended || phase == .cancelled { lastPhaseEnd = now }
        gesture?.last = now
        guard var g = gesture, g.owner != .elsewhere, let p = g.probe?.probe, let strip = p.scrollView, let column = p.column else {
            if momentum == .ended || momentum == .cancelled { gesture = nil }
            return false
        }
        if g.owner == .pending, dy != 0 { g.owner = Self.follows(strip, dy: dy) ? .strip : .column }
        gesture = g

        if g.owner != .pending, dy != 0 {
            let target = g.owner == .strip ? strip : column
            // The window's points to the scroll view's own: the interface scale draws the page (`InterfaceScale`).
            let travel = -dy * (precise ? 1 : Self.pointsPerLine) / max(p.place?.factor ?? 1, 0.01)
            move(target, by: travel, animated: !precise)
            if target === strip { p.indicator?.flash() }
        }
        // Its end: momentum's, a phase's with none after it, a wheel's rest.
        ending?.cancel()
        if momentum == .ended || momentum == .cancelled {
            end()
        } else if phase == .ended || phase == .cancelled {
            schedule(after: 0.12)
        } else if plain {
            schedule(after: Self.wheelGap)
        } else {
            schedule(after: 0.5)                                    // a stream whose end never comes
        }
        return true
    }

    private func schedule(after seconds: Double) {
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.end() } }
        ending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func end() {
        ending?.cancel(); ending = nil
        if let g = gesture, g.owner == .strip { settle(g) }
        gesture = nil
    }

    /// The strip at the end of its gesture: eased to the nearest place of rest.
    private func settle(_ g: Gesture) {
        guard let p = g.probe?.probe, let strip = p.scrollView else { return }
        let at = strip.contentView.bounds.origin.y
        let from = aim.flatMap { $0.view == ObjectIdentifier(strip) && Date().timeIntervalSince($0.at) < 0.3 ? $0.y : nil } ?? at
        let rests = p.rests(Double(strip.contentView.bounds.height))
        guard let to = rests.min(by: { abs($0 - Double(from)) < abs($1 - Double(from)) }), abs(CGFloat(to) - at) > 0.5 else { return }
        aim = nil
        Self.scroll(strip, to: CGFloat(to), seconds: 0.18)
        p.indicator?.flash()
    }

    /// The strip under `at`: its window on the page holds the point, it is shown, and nothing is presented over it.
    private func probe(in window: NSWindow, at: CGPoint) -> Probe? {
        probes.removeAll { $0.probe == nil }
        for w in probes.reversed() {
            guard let p = w.probe, let place = p.place, place.window === window, place.takes(at),
                  let scroll = p.scrollView, p.column != nil, !MacScrollMonitor.unseen(scroll) else { continue }
            // Only where the strip shows: AppKit finds the strip there, something in it, or (at the maker's name held over
            // it) the column it is in. Off the column's own window, or under another scroll view, it finds neither.
            guard let over = MacScrollMonitor.scrollView(at: at, in: window),
                  over.isDescendant(of: scroll) || scroll.isDescendant(of: over) else { continue }
            return p
        }
        return nil
    }

    private func move(_ scroll: NSScrollView, by travel: CGFloat, animated: Bool) {
        let id = ObjectIdentifier(scroll)
        var from = scroll.contentView.bounds.origin.y
        if animated, let aim, aim.view == id, Date().timeIntervalSince(aim.at) < 0.3 { from = aim.y }
        let y = Self.held(from + travel, in: scroll)
        aim = animated ? (id, y, Date()) : nil
        guard y != scroll.contentView.bounds.origin.y else { return }
        Self.scroll(scroll, to: y, seconds: animated ? 0.2 : 0)
    }

    /// `y` held to where `scroll` can go, as AppKit has its ends.
    private static func held(_ y: CGFloat, in scroll: NSScrollView) -> CGFloat {
        let clip = scroll.contentView
        return clip.constrainBoundsRect(NSRect(origin: NSPoint(x: clip.bounds.origin.x, y: y), size: clip.bounds.size)).origin.y
    }

    /// `scroll` at `y` of its content (SwiftUI's, whose y runs down), eased over `seconds` or at once. At once goes through
    /// the animator too, which ends an easing still under way.
    static func scroll(_ scroll: NSScrollView, to y: CGFloat, seconds: Double) {
        let clip = scroll.contentView, to = NSPoint(x: clip.bounds.origin.x, y: y)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = seconds
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            clip.animator().setBoundsOrigin(to)
        }
        if seconds == 0 { clip.scroll(to: to) }
        scroll.reflectScrolledClipView(clip)
    }

    /// The strip of `place` moved for the app (a chosen card brought into view), where SwiftUI cannot (before macOS 15).
    func scroll(_ place: WindowPlace, to y: CGFloat, seconds: Double) {
        guard let strip = probes.lazy.compactMap(\.probe).first(where: { $0.place === place })?.scrollView else { return }
        aim = nil
        Self.scroll(strip, to: Self.held(y, in: strip), seconds: seconds)
    }
}

/// A strip's scroll indicator at its left edge, the panel's: a thin rounded bar as long as the window's share of the
/// strip's cards, where the window is among them. Shown while the strip moves and a second after, as the Mac's overlay
/// scroll bars are; not shown where every card is in the window. A subview of the strip's scroll view, over its clip
/// view, so it stays where it is as the cards scroll.
///
/// The Mac's own scroller on the right is not shown, under "Always show scroll bars" too: the strip asks for none
/// (`.scrollIndicators(.never)`), and one made all the same (a change of the system's scroller style) is taken away here.
@MainActor
final class StripIndicator {
    weak var scroll: NSScrollView?
    private let bar = Bar()
    private var watches: [NSObjectProtocol] = []
    private var fade: DispatchWorkItem?
    static let width: CGFloat = 5, inset: CGFloat = 2.5

    private final class Bar: NSView {
        private static let colour = NSColor(name: nil) { look in
            look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(white: 1, alpha: 0.42) : NSColor(white: 0, alpha: 0.38)
        }
        override func draw(_ dirtyRect: NSRect) {
            Self.colour.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: StripIndicator.width / 2, yRadius: StripIndicator.width / 2).fill()
        }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    /// The strip's own native vertical scroller, taken away.
    static func hideNative(in scroll: NSScrollView) {
        if scroll.hasVerticalScroller { scroll.hasVerticalScroller = false }
    }

    init(_ scroll: NSScrollView) {
        self.scroll = scroll
        bar.identifier = NSUserInterfaceItemIdentifier("v5.develop.grid.indicator")
        bar.alphaValue = 0
        scroll.addSubview(bar, positioned: .above, relativeTo: scroll.contentView)
        scroll.contentView.postsBoundsChangedNotifications = true
        scroll.contentView.postsFrameChangedNotifications = true
        scroll.documentView?.postsFrameChangedNotifications = true
        watch(NSView.boundsDidChangeNotification, scroll.contentView) { $0.flash() }
        watch(NSView.frameDidChangeNotification, scroll.contentView) { $0.lay() }
        if let content = scroll.documentView { watch(NSView.frameDidChangeNotification, content) { $0.lay() } }
        // A change of "Show scroll bars" (or a mouse plugged in under "Automatic").
        watch(NSScroller.preferredScrollerStyleDidChangeNotification, nil) { me in DispatchQueue.main.async { [weak me] in me?.lay() } }
        lay()
    }

    private func watch(_ name: Notification.Name, _ object: Any?, _ act: @escaping @MainActor (StripIndicator) -> Void) {
        // No queue: at once, on the main thread, where AppKit posts these.
        watches.append(NotificationCenter.default.addObserver(forName: name, object: object, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { if let self { act(self) } }
        })
    }

    func detach() {
        for w in watches { NotificationCenter.default.removeObserver(w) }
        watches = []
        fade?.cancel()
        bar.removeFromSuperview()
    }

    /// Shown for a moment, as the strip moves or appears.
    func flash() {
        lay()
        guard let scroll, Self.tall(scroll) > scroll.contentView.bounds.height + 0.5 else { bar.alphaValue = 0; return }
        fade?.cancel()
        if bar.alphaValue < 1 { ease(to: 1, over: 0.12) }
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.ease(to: 0, over: 0.35) } }
        fade = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
    }

    private func ease(to alpha: CGFloat, over seconds: Double) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = seconds
            bar.animator().alphaValue = alpha
        }
    }

    /// How tall the strip's content is.
    private static func tall(_ scroll: NSScrollView) -> CGFloat { scroll.documentView?.frame.height ?? 0 }

    private func lay() {
        guard let scroll else { return }
        Self.hideNative(in: scroll)
        let window = scroll.contentView.bounds.height, content = max(Self.tall(scroll), 1)
        guard content > window + 0.5, window > 0 else { bar.alphaValue = 0; return }
        let track = window - 2 * Self.inset
        let length = max(track * window / content, 24)
        let range = max(content - window, 1)
        let at = min(max(scroll.contentView.bounds.origin.y / range, 0), 1)
        let y = Self.inset + (track - length) * at
        bar.frame = CGRect(x: Self.inset, y: scroll.isFlipped ? y : scroll.bounds.height - y - length, width: Self.width, height: length)
    }
}
