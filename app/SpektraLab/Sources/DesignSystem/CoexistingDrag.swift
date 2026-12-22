//  CoexistingDrag.swift — the drag the app's own controls take: sliders, rulers, the curve, the pads.
//
//  From the press's first moment, in the control's own points, with the keys held and the event's time. On the Mac a
//  pointer's drag is never a scroll (the wheel scrolls), so it is SwiftUI's `DragGesture`, beside whatever the control
//  stands in.

import AppKit
import SwiftUI

struct CoexistingDragValue {
    var start: CGPoint
    var location: CGPoint
    var translation: CGSize
    /// When the system received the event this value is of (`NSEvent.timestamp`, the uptime clock that
    /// `CACurrentMediaTime` reads); nil where it is not known.
    var eventTime: TimeInterval? = nil
    /// A mouse's or a trackpad's: always, on the Mac.
    var pointer = true
    /// The keys held (⇧ ⌥ ⌘) as the event came: a number box's drag is coarse or fine by them.
    var modifiers: NSEvent.ModifierFlags = []
}

private struct CoexistingDrag: ViewModifier {
    var beginsOn: ((CGPoint) -> Bool)?
    var onChanged: (CoexistingDragValue) -> Void
    var onEnd: (CoexistingDragValue) -> Void
    /// Nil between drags; false for one that began where `beginsOn` refuses.
    @State private var taken: Bool?
    @State private var last: CoexistingDragValue?
    @GestureState private var held = false

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .updating($held) { _, held, _ in held = true }
                .onChanged { v in
                    let ours = taken ?? (beginsOn?(v.startLocation) ?? true)
                    if taken == nil { taken = ours }
                    guard ours else { return }
                    let value = Self.value(v)
                    last = value
                    onChanged(value)
                }
                .onEnded { v in
                    if taken == true { onEnd(Self.value(v)) }
                    taken = nil; last = nil
                }
        )
        // A drag the system takes away (the window resigns, the view is rebuilt) ends too.
        .onChange(of: held) { _, held in
            guard !held, let was = taken else { return }
            if was, let last { onEnd(last) }
            taken = nil; last = nil
        }
    }

    private static func value(_ v: DragGesture.Value) -> CoexistingDragValue {
        CoexistingDragValue(start: v.startLocation, location: v.location, translation: v.translation,
                            eventTime: NSApp.currentEvent?.timestamp, modifiers: MacPointer.modifiers)
    }
}

extension View {
    func dragBesideScroll(beginsOn: ((CGPoint) -> Bool)? = nil,
                          onChanged: @escaping (CoexistingDragValue) -> Void,
                          onEnded: @escaping () -> Void = {}) -> some View {
        dragBesideScroll(beginsOn: beginsOn, onChanged: onChanged, onEnd: { _ in onEnded() })
    }

    /// The same, told at the end how the drag ended.
    func dragBesideScroll(beginsOn: ((CGPoint) -> Bool)? = nil,
                          onChanged: @escaping (CoexistingDragValue) -> Void,
                          onEnd: @escaping (CoexistingDragValue) -> Void) -> some View {
        modifier(CoexistingDrag(beginsOn: beginsOn, onChanged: onChanged, onEnd: onEnd))
    }
}
