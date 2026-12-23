//  LightTableGestures.swift — the pointer and the trackpad on the light table's view (design/lighttable, "Gestures").
//
//  No long press anywhere (RFC-045 §2). Who owns a press is settled before anything moves and kept
//  until it is let go of (RFC-043):
//
//  - **A drag** on a film carries it (lifted, to the top, chosen, kept on the light); on the empty
//    table it pans the view while the view is zoomed. *The film wins*: a press on a film always means
//    the film (Freeform's rule).
//  - **A wheel, a two-finger scroll, a pinch** zoom the table about the pointer — even over a film: films
//    never scale (`zoom`).
//  - **A click** chooses the film under it and brings it to the top, with no wait for a double click; a click
//    on the empty table, or on the chosen film again, puts the choice back.
//  - **A double click** zooms: off a film to 2.5× there, on a film so the film fills the view; back to
//    fit when zoomed. The double click's first click has already chosen; its second is not taken as a click.
//  - **The Loupe tool on**: the lens follows the pointer, pressed or not; the zoom stands still.
//  - **The Click tool on** (the website's 点击): a click picks a film up and the next puts it down; a drag from
//    just outside a corner turns it about its centre; two fingers turning on a trackpad turn the film under
//    them, once they turn 5° before their spread changes 8% — otherwise they zoom.
//
//  AppKit's events, given by the view (`LightTableMetalView`): `mouseDown` … `mouseUp`, `mouseMoved`, `magnify`,
//  `rotate`; the scroll, momentum included, from `MacScrollMonitor` (MacScrollZoom.swift). The arithmetic is
//  `LightTableTouch.swift`'s, which knows the pointer as one finger and a zoom as two, one either side of it.
//
//  **The log** (`Log.note(.lighttable, "gesture", …)`): one record a drag — what it did, its length, the zoom
//  from and to, the largest step of the view's centre and the largest slip of the table under the pointer (a
//  jump shows there), and the frames the screen was given meanwhile (`LightTableMetalView.FrameClock`: whether
//  it ran at 120 Hz).
//
//  The page's own words for the loupe and the Click tool come in as `loupeMode` and `clickMode`.

import AppKit

@MainActor
final class LightTableGestures {
    /// The thresholds that decide two fingers on a trackpad over a film (design/lighttable, "Conflicts").
    static let turnStart = 5 * LightTable.deg
    static let spreadStart = 0.08
    /// How far a press moves before it is a drag, and before it no longer lifts the film under it, points.
    static let slop = 8.0, pressSlop = 6.0

    private weak var view: LightTableMetalView?
    private let loupeMode: () -> Bool
    /// The Click tool is on. Off: a film is dragged (拖动, Drag).
    private let clickMode: () -> Bool

    /// The left button held: where it went down, where it is, and whether it has become a drag.
    private struct Press {
        let start: CGPoint
        var at: CGPoint
        let clicks: Int
        var shift = false
        var drags = false
    }
    private var press: Press?
    private var owner: Owner = .none
    private var trace: LightTableTrace?

    /// What a drag holds.
    private enum Owner: Equatable {
        case none, view, film(UUID), loupe
        /// A film turned by the pointer from just outside a corner, about its centre: the turn it began
        /// at, the pointer's last angle about the centre, and how far the pointer has turned since.
        case corner(UUID, r0: Double, prev: Double, turned: Double)
        var name: String {
            switch self {
            case .none: "none"
            case .view: "view"
            case .film: "drag"
            case .loupe: "loupe"
            case .corner: "corner"
            }
        }
    }

    private init(view: LightTableMetalView, loupeMode: @escaping () -> Bool, clickMode: @escaping () -> Bool) {
        self.view = view
        self.loupeMode = loupeMode
        self.clickMode = clickMode
    }

    static func attach(to view: LightTableMetalView, loupeMode: @escaping () -> Bool, clickMode: @escaping () -> Bool = { false }) {
        let g = LightTableGestures(view: view, loupeMode: loupeMode, clickMode: clickMode)
        view.gestures = g
        MacScrollMonitor.shared.install()
        MacScrollMonitor.shared.register(view, accepts: { [weak view] p in view?.shows(p) ?? false }) { [weak g] phase, dy, p in
            let state: PressState = switch phase { case .began: .began; case .changed: .changed; case .ended: .ended }
            g?.zoom(state, by: .scroll, scale: exp(Double(dy) * 0.006), at: p)
        }
    }

    static func detach(from view: LightTableMetalView) {
        MacScrollMonitor.shared.unregister(view)
        view.gestures = nil
    }

    // MARK: the button

    func down(_ e: NSEvent) {
        guard let view else { return }
        let c = view.controller, p = view.place(of: e)
        endPad()
        press = Press(start: p, at: p, clicks: e.clickCount, shift: e.modifierFlags.contains(.shift))
        c.fingers(down: true)
        c.press(loupeMode() || clickMode() ? nil : c.film(at: p))
        if loupeMode() { beginDrag() }          // the lens is there at once
    }

    func dragged(_ e: NSEvent) {
        guard let view, var d = press else { return }
        d.at = view.place(of: e)
        d.shift = e.modifierFlags.contains(.shift)
        press = d
        if d.drags { step(at: CACurrentMediaTime()); return }
        let far = hypot(d.at.x - d.start.x, d.at.y - d.start.y)
        if far > Self.pressSlop { view.controller.press(nil) }
        if far > Self.slop { beginDrag() }
    }

    func up(_ e: NSEvent) {
        guard let view, let d = press else { return }
        let c = view.controller
        press = nil
        c.press(nil)
        if d.drags {
            finish(at: CACurrentMediaTime(), d)
        } else {
            click(at: view.place(of: e), clicks: d.clicks)
        }
        c.fingers(down: false)
    }

    /// Everything under way let go of where it is, and no click made of it: the view changed shape, a menu opens.
    func cancel() {
        endPad()
        guard let view, let d = press else { return }
        press = nil
        view.controller.press(nil)
        if d.drags { finish(at: CACurrentMediaTime(), d) }
        view.controller.fingers(down: false)
    }

    // MARK: clicks

    private func click(at p: CGPoint, clicks: Int) {
        guard let view else { return }
        let c = view.controller, double = clicks > 0 && clicks % 2 == 0
        if clickMode() {
            // The Click tool's two clicks on a film are a pick-up and a put-down (the website's: no zoom on a film).
            let onFilm = c.held != nil || c.film(at: p) != nil
            // The website's Click tool: a film in hand is put down where the pointer has carried it; else the
            // film under the click is picked up; a click on the empty table lets the choice go.
            if c.held != nil { c.follow(p); c.putDown() }
            else if let id = c.film(at: p) { c.pickUp(id, at: p) }
            else { c.select(nil) }
            if double, !onFilm { c.doubleTap(at: p) }
            return
        }
        if double { c.doubleTap(at: p); return }
        if let id = c.film(at: p), id != c.selected {
            c.select(id)
            c.bringToTop(id)
        } else {
            c.select(nil)
        }
    }

    // MARK: the drag

    private func beginDrag() {
        guard let view, var d = press else { return }
        let c = view.controller, now = CACurrentMediaTime()
        d.drags = true
        press = d
        trace = LightTableTrace(at: now, zoom: c.viewport.zoom)
        view.frameClock.start(at: now)
        decide(d)
        step(at: now)
    }

    /// Who owns the drag: settled as it begins.
    private func decide(_ d: Press) {
        guard let view else { owner = .none; return }
        let c = view.controller
        if loupeMode() { owner = .loupe; return }
        if clickMode() {
            // The Click tool: a drag from just outside a corner turns the film about its centre; a drag
            // anywhere else moves no film (only Drag does), and pans the view while it is zoomed.
            if c.held == nil, let id = cornerFilm(at: d.start), let it = c.model.item(id), let a = angle(about: id, d.start) {
                owner = .corner(id, r0: it.rot, prev: a, turned: 0)
                c.beginTurn(id)
                return
            }
        } else if let id = c.film(at: d.start) {
            // the film wins: the one under where the button went down
            owner = .film(id)
            c.beginCarry(id, [d.start], turns: false)
            return
        }
        if c.viewport.isZoomed || !c.viewport.isSettled { owner = .view; c.beginHold([d.at]) } else { owner = .none }
    }

    private func step(at now: Double) {
        guard let view, let d = press else { return }
        let c = view.controller, before = c.viewport
        switch owner {
        case .view:
            c.hold([d.at])
        case .film:
            c.carry([d.at])
        case .loupe:
            c.loupe(at: d.at)
        case .corner(let id, let r0, let prev, let turned):
            // Free, settling square within 4°; with ⇧ in 15° steps (Photoshop's free transform, the website's).
            guard let a = angle(about: id, d.at) else { break }
            let total = turned + LightTable.unwind(a - prev)
            owner = .corner(id, r0: r0, prev: a, turned: total)
            c.turnFreely(id, to: LightTable.settle(r0 + total, steps: d.shift))
        case .none:
            break
        }
        trace?.kind(owner.name)
        trace?.step([(id: 0, at: d.at)], at: now, from: before, to: c.viewport)
    }

    private func finish(at now: Double, _ d: Press) {
        guard let view else { return }
        let c = view.controller
        switch owner {
        case .view: c.endHold(about: d.at)
        case .film: c.endCarry()
        case .corner(let id, _, _, _): c.endTurn(id)
        case .loupe, .none: break
        }
        owner = .none
        guard var t = trace else { return }
        trace = nil
        t.finish(at: now, zoom: c.viewport.zoom)
        var fields = t.fields
        for (k, v) in view.frameClock.fields(at: now) { fields[k] = v }
        Log.note(.lighttable, "gesture", fields)
    }

    /// Just outside a corner of a film, within 15 points, top film first: the film, for the Click tool's turn
    /// by a corner.
    static let cornerZone = 15.0

    private func cornerFilm(at p: CGPoint) -> UUID? {
        guard let view, view.controller.film(at: p) == nil else { return nil }
        let c = view.controller, w = c.viewport.toWorld(p), zone = Self.cornerZone / c.viewport.s
        for id in c.model.order.reversed() {
            guard let it = c.model.item(id), it.on else { continue }
            let co = cos(it.rot), si = sin(it.rot), dx = w.x - it.x, dy = w.y - it.y
            let u = dx * co + dy * si, v = -dx * si + dy * co
            let ku = u < 0 ? -1.0 : 1.0, kv = v < 0 ? -1.0 : 1.0
            if hypot(u - ku * it.w / 2, v - kv * it.h / 2) <= zone { return id }
        }
        return nil
    }

    /// The pointer's angle about a film's centre, on the table.
    private func angle(about id: UUID, _ p: CGPoint) -> Double? {
        guard let view, let it = view.controller.model.item(id) else { return nil }
        let w = view.controller.viewport.toWorld(p)
        return atan2(w.y - it.y, w.x - it.x)
    }

    // MARK: the pointer with no button down

    /// The website's `pointermove`: a film picked up follows the pointer; with the loupe on, the lens is under
    /// it, and goes when the pointer leaves the table (for a panel over it too).
    func hovered(_ e: NSEvent) {
        guard let view, press == nil else { return }
        let c = view.controller, lens = loupeMode()
        guard lens || c.held != nil else { return }
        let p = view.place(of: e)
        guard view.shows(p) else { left(); return }
        if c.held != nil { c.follow(p) }
        if lens { c.loupe(at: p) }
    }

    func left() {
        guard let view, press == nil, loupeMode(), view.controller.loupeOn else { return }
        view.controller.loupe(at: nil)
    }

    // MARK: the zoom

    /// The zoom as two fingers would make it, about the pointer — a hold of the view
    /// (`LightTableController.beginHold`) taken with two points either side of it, their spread
    /// scaled by the scroll's travel or the pinch's scale — so the limits, the rubber band and the
    /// settle are the fingers' own. 100 pt of scroll is ×1.8, as on the develop page.
    private static let zoomSpread = 100.0
    /// What zooms now: a scroll still gliding gives way to a pinch, and what is left of it then moves nothing.
    private enum Zoomer { case scroll, pinch }
    private var zoomer: Zoomer?

    private func zoom(_ state: PressState, by source: Zoomer, scale k: Double, at p: CGPoint) {
        guard let view else { return }
        let c = view.controller, d = Self.zoomSpread * max(k, 0.05)
        let points = [CGPoint(x: p.x - d, y: p.y), CGPoint(x: p.x + d, y: p.y)]
        switch state {
        case .began:
            guard !loupeMode(), press == nil else { return }
            zoomer = source
            c.fingers(down: true)
            c.beginHold([CGPoint(x: p.x - Self.zoomSpread, y: p.y), CGPoint(x: p.x + Self.zoomSpread, y: p.y)])
            c.hold(points)
        case .changed:
            guard zoomer == source else { return }
            c.hold(points)
        case .ended:
            guard zoomer == source else { return }
            endZoom(about: p)
        }
    }

    private func endZoom(about p: CGPoint) {
        guard zoomer != nil, let view else { return }
        zoomer = nil
        view.controller.endHold(about: p)
        view.controller.fingers(down: false)
    }

    // MARK: two fingers on a trackpad: the pinch and the turn

    /// What two fingers have done since they began. AppKit tells the spread and the turn as two streams of
    /// events, at once; only one of them is acted on.
    private struct Pad {
        enum Does { case undecided(UUID), zoom(from: Double), turn(UUID, r0: Double), nothing }
        var does: Does
        /// Their spread over what it was, and their turn, radians counter-clockwise as they are seen.
        var scale = 1.0
        var turned = 0.0
        var at: CGPoint
        var pinches = false
        var turns = false
    }
    private var pad: Pad?
    private var padEnd: DispatchWorkItem?

    func magnified(_ e: NSEvent) {
        twoFingers(e, turn: false) { $0.scale *= max(0.05, 1 + Double(e.magnification)) }
    }

    /// AppKit's rotation is in degrees, counter-clockwise; the table's angles are counter-clockwise too.
    func rotated(_ e: NSEvent) {
        twoFingers(e, turn: true) { $0.turned += Double(e.rotation) * LightTable.deg }
    }

    private func twoFingers(_ e: NSEvent, turn: Bool, _ change: (inout Pad) -> Void) {
        guard let view else { return }
        let c = view.controller, p = view.place(of: e), phase = e.phase
        if phase == .mayBegin { return }
        // A gesture whose end never came.
        if phase.contains(.began), let now = pad, turn ? now.turns : now.pinches { endPad() }
        if pad == nil {
            guard phase.contains(.began) || phase.isEmpty, press == nil, !loupeMode() else { return }
            if clickMode(), c.held == nil, let id = c.film(at: p) {
                pad = Pad(does: .undecided(id), at: p)
            } else {
                // Only the Click tool, over a film, has a use for a turn: anywhere else it leaves the pinch alone.
                guard !turn else { return }
                pad = Pad(does: .zoom(from: 1), at: p)
                zoom(.began, by: .pinch, scale: 1, at: p)
            }
        }
        guard var now = pad else { return }
        if turn { now.turns = true } else { now.pinches = true }
        now.at = p
        change(&now)
        switch now.does {
        case .undecided(let id):
            if abs(now.scale - 1) >= Self.spreadStart {
                // held from where the fingers are now, so the zoom starts without a jump
                now.does = .zoom(from: now.scale)
                zoom(.began, by: .pinch, scale: 1, at: p)
            } else if abs(now.turned) >= Self.turnStart {
                if let it = c.model.item(id) {
                    now.does = .turn(id, r0: it.rot)
                    c.beginTurn(id)
                    c.turnFreely(id, to: LightTable.settle(it.rot + now.turned))
                } else {
                    now.does = .nothing
                }
            }
        case .zoom(let from):
            if !turn { zoom(.changed, by: .pinch, scale: now.scale / from, at: p) }
        case .turn(let id, let r0):
            // Settling square within 4° (Safari's `gesturechange` on the website).
            if turn { c.turnFreely(id, to: LightTable.settle(r0 + now.turned)) }
        case .nothing:
            break
        }
        if phase.contains(.ended) || phase.contains(.cancelled) {
            if turn { now.turns = false } else { now.pinches = false }
        }
        pad = now
        padEnd?.cancel()
        padEnd = nil
        if !now.turns && !now.pinches { endPad(); return }
        if phase.isEmpty {
            // Events with no phases (a mouse's utility): over when they rest.
            let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.endPad() } }
            padEnd = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
        }
    }

    private func endPad() {
        padEnd?.cancel()
        padEnd = nil
        let was = pad
        pad = nil
        if case .turn(let id, _)? = was?.does { view?.controller.endTurn(id) }
        // The pinch's zoom, or a scroll's still gliding: what comes of it after this moves nothing.
        if zoomer != nil, let view { endZoom(about: was?.at ?? view.controller.viewport.middle) }
    }
}
