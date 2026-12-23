//  MaskPointer.swift — the pointer over the picture while a mask tool is lit (2.4.0 A1; MASKS-SPEC §6.2):
//  the press, the drag with every event of it, the hover, the brush's circle, and the layer a stroke is
//  drawn live into (`MaskLive`).
//
//  **The circle is a layer, not view state.** A pointer written into `@State` moves the brush's circle only when the
//  stage's body is evaluated again and drawn — after the session's work for the move, in the next SwiftUI update. Here
//  the gestures are SwiftUI's, whose points are the page's own whatever it is scaled by, and each is handed to the
//  `NSView` behind them (`MaskPointerView`) in the event's own handler: the circle is a layer moved there (implicit
//  animations off), so it is under the pointer in the frame that event is drawn in, whatever the main actor does next.
//
//  The view is on the stage whether or not a tool is lit (it is where the stage tells `MaskLive` its place), and takes
//  the pointer only while one is: with none it is not hit, and the canvas's own gestures have the picture.

import SwiftUI
import AppKit
import Metal
import QuartzCore

struct MaskPointer: View {
    /// A tool is lit: the view takes the pointer.
    var lit: Bool
    var label: String
    /// What the brush's circle is drawn from, as a word: a change (a size key, the tool, the zoom) redraws it.
    var ringKey: String
    var place: MaskLive.Place?
    /// The circle's radius and its hardness's inner radius at a point (view points); nil: no circle there.
    var ring: (CGPoint) -> (r: CGFloat, inner: CGFloat)?
    var began: (CGPoint) -> Void
    var moved: (CGPoint, [CGPoint], TimeInterval?) -> Void
    var ended: () -> Void
    var hovered: (CGPoint?) -> Void

    /// The view behind the gestures.
    final class Hand { weak var view: MaskPointerView? }
    @State private var hand = Hand()

    var body: some View {
        MaskPointerLayers(hand: hand, ringKey: ringKey, place: place, ring: ring, began: began, moved: moved, ended: ended, hovered: hovered)
            .overlay {
                Color.clear.contentShape(Rectangle())
                    .onContinuousHover { phase in
                        if case .active(let p) = phase { hand.view?.hover(p) } else { hand.view?.hover(nil) }
                    }
                    .dragBesideScroll(onChanged: { v in hand.view?.dragged(v) }, onEnd: { v in hand.view?.lifted(v) })
                    .accessibilityElement()
                    .accessibilityLabel(label)
                    .accessibilityIdentifier("mask.stage")
                    .accessibilityHidden(!lit)
            }
            .allowsHitTesting(lit)
    }
}

private struct MaskPointerLayers: NSViewRepresentable {
    let hand: MaskPointer.Hand
    var ringKey: String
    var place: MaskLive.Place?
    var ring: (CGPoint) -> (r: CGFloat, inner: CGFloat)?
    var began: (CGPoint) -> Void
    var moved: (CGPoint, [CGPoint], TimeInterval?) -> Void
    var ended: () -> Void
    var hovered: (CGPoint?) -> Void

    func makeNSView(context: Context) -> MaskPointerView {
        let v = MaskPointerView(frame: .zero)
        hand.view = v
        return v
    }

    func updateNSView(_ v: MaskPointerView, context: Context) {
        hand.view = v
        v.ring = ring
        v.began = began
        v.moved = moved
        v.ended = ended
        v.hovered = hovered
        if place != MaskLive.shared.place { MaskLive.shared.place = place }
        if v.ringKey != ringKey { v.ringKey = ringKey; v.refreshRing() }
    }

    static func dismantleNSView(_ v: MaskPointerView, coordinator: ()) {
        if MaskLive.shared.layer === v.live { MaskLive.shared.uncover() }
    }
}

/// The layers over the picture, y down, and what the pointer does to them. It is never hit itself.
final class MaskPointerView: NSView {
    var ring: (CGPoint) -> (r: CGFloat, inner: CGFloat)? = { _ in nil }
    var began: (CGPoint) -> Void = { _ in }
    var moved: (CGPoint, [CGPoint], TimeInterval?) -> Void = { _, _, _ in }
    var ended: () -> Void = {}
    var hovered: (CGPoint?) -> Void = { _ in }
    var ringKey = ""

    /// The live stroke's layer (`MaskLive`), under the circle.
    let live = CAMetalLayer()
    private let circle = CALayer()
    private let shade = CAShapeLayer(), rim = CAShapeLayer(), inner = CAShapeLayer(), cross = CAShapeLayer()
    private var drawn: (r: CGFloat, inner: CGFloat)?
    /// Where the pointer is (view points), as the last event left it.
    private(set) var at: CGPoint?
    /// The press under way: where it began, and its last event.
    private var start: CGPoint?
    private var last: CGPoint?

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        live.pixelFormat = .bgra8Unorm
        live.colorspace = CGColorSpace(name: CGColorSpace.displayP3)
        live.isOpaque = false
        live.framebufferOnly = true
        live.maximumDrawableCount = 3
        live.displaySyncEnabled = false
        live.isHidden = true
        live.device = MTLCreateSystemDefaultDevice()
        live.actions = ["bounds": NSNull(), "position": NSNull(), "frame": NSNull(), "hidden": NSNull(), "contents": NSNull()]
        layer?.addSublayer(live)
        // The circle as the stage drew it (§6.2): a dark rim under a white one, the hardness's dashed circle, a cross.
        shade.strokeColor = NSColor.black.withAlphaComponent(0.4).cgColor; shade.lineWidth = 3
        rim.strokeColor = NSColor.white.cgColor; rim.lineWidth = 1.5
        inner.strokeColor = NSColor.white.withAlphaComponent(0.85).cgColor; inner.lineWidth = 1; inner.lineDashPattern = [3, 3]
        cross.strokeColor = NSColor.white.cgColor; cross.lineWidth = 1
        cross.shadowColor = NSColor.black.cgColor; cross.shadowOpacity = 0.6; cross.shadowRadius = 0.5; cross.shadowOffset = .zero
        let c = CGMutablePath()
        c.move(to: CGPoint(x: -4, y: 0)); c.addLine(to: CGPoint(x: 4, y: 0))
        c.move(to: CGPoint(x: 0, y: -4)); c.addLine(to: CGPoint(x: 0, y: 4))
        cross.path = c
        for s in [shade, rim, inner, cross] {
            s.fillColor = nil
            s.actions = ["path": NSNull(), "position": NSNull(), "hidden": NSNull()]
            circle.addSublayer(s)
        }
        circle.actions = ["position": NSNull(), "hidden": NSNull(), "bounds": NSNull()]
        circle.isHidden = true
        layer?.addSublayer(circle)
        MaskLive.shared.layer = live
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        frameProbe?.invalidate(); frameProbe = nil
        guard let window else { return }
        MaskLive.shared.layer = live
        scaled(window.backingScaleFactor)
        if let fps = window.screen?.maximumFramesPerSecond, fps > 0 { MaskLive.shared.frameSeconds = 1 / Double(fps) }
        // The display's own frame where the window is (a Mac's screens differ: 160 Hz, 120 Hz), read from a display
        // link of this view for a few frames.
        let link = displayLink(target: self, selector: #selector(probed(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 240, preferred: 240)
        link.add(to: .main, forMode: .common)
        frameProbe = link
        frames = []
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if let window { scaled(window.backingScaleFactor) }
    }

    /// The screen's pixels to a point, for the circle's shapes (the live layer's is `MaskLive`'s own at each stroke).
    private func scaled(_ scale: CGFloat) {
        if live.isHidden { live.contentsScale = scale }
        for s in [shade, rim, inner, cross] { s.contentsScale = scale }
    }

    private var frameProbe: CADisplayLink?
    private var frames: [CFTimeInterval] = []

    @objc private func probed(_ link: CADisplayLink) {
        frames.append(link.targetTimestamp - link.timestamp)
        guard frames.count >= 12 else { return }
        let sorted = frames.sorted()
        MaskLive.shared.frameSeconds = sorted[sorted.count / 2]
        link.invalidate()
        frameProbe = nil
    }

    // MARK: the circle

    /// The circle at `p`, now: moved in this event's transaction, its paths redrawn only when its size changed.
    func place(_ p: CGPoint?) {
        at = p
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let p, let g = ring(p) else { circle.isHidden = true; return }
        if drawn.map({ abs($0.r - g.r) > 0.25 || abs($0.inner - g.inner) > 0.25 }) ?? true {
            drawn = g
            let o = CGRect(x: -g.r, y: -g.r, width: 2 * g.r, height: 2 * g.r)
            shade.path = CGPath(ellipseIn: o, transform: nil)
            rim.path = shade.path
            if g.inner > 0 {
                inner.path = CGPath(ellipseIn: CGRect(x: -g.inner, y: -g.inner, width: 2 * g.inner, height: 2 * g.inner), transform: nil)
                inner.isHidden = false
            } else {
                inner.isHidden = true
            }
        }
        circle.position = p
        circle.isHidden = false
    }

    #if DEBUG
    /// The circle as its layer stands now (its model, before any frame is drawn): where and how large; nil hidden.
    var ringNow: (at: CGPoint, r: CGFloat)? { circle.isHidden ? nil : (circle.position, drawn?.r ?? 0) }
    #endif

    /// The circle's settings changed (a size key, the tool, the zoom): drawn again where the pointer is.
    func refreshRing() {
        drawn = nil
        place(at)
    }

    // MARK: the pointer

    /// The pointer over the view with no button down; nil as it leaves.
    func hover(_ p: CGPoint?) {
        place(p)
        hovered(p)
    }

    /// One event of a press: its first is the press itself.
    func dragged(_ v: CoexistingDragValue) {
        guard let from = start else {
            start = v.location
            last = v.location
            place(v.location)
            began(v.location)
            return
        }
        guard v.location != last else { return }
        last = v.location
        place(v.location)
        moved(from, [v.location], v.eventTime)
    }

    /// The press lifted, or taken away.
    func lifted(_ v: CoexistingDragValue) {
        if let start, v.location != last { moved(start, [v.location], v.eventTime) }
        start = nil
        last = nil
        ended()
    }
}
