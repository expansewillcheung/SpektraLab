//  MacGestureCompat.swift — the Mac's clicks, marquees and presses, with the keys they were made with.
//
//  SwiftUI's own gestures: a pointer's drag never meets a scroll on the Mac (the wheel scrolls), so nothing here has to
//  give way to one. SwiftUI tells no modifier keys with a gesture; they are the current event's (`MacPointer.modifiers`).

import AppKit
import SwiftUI

/// Where a press stands.
enum PressState { case began, changed, ended }

/// A press held and moved: `.began` at the first event, `.changed`, `.ended`.
private struct PressAndMove: ViewModifier {
    let minimumDistance: CGFloat
    let action: (PressState, (now: CGPoint, start: CGPoint), NSEvent.ModifierFlags) -> Void
    @State private var active = false
    @GestureState private var held = false
    @State private var last: (now: CGPoint, start: CGPoint) = (.zero, .zero)

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: minimumDistance, coordinateSpace: .local)
                .updating($held) { _, held, _ in held = true }
                .onChanged { value in
                    let state: PressState = active ? .changed : .began
                    active = true
                    last = (value.location, value.startLocation)
                    action(state, last, MacPointer.modifiers)
                }
                .onEnded { value in
                    active = false
                    action(.ended, (value.location, value.startLocation), MacPointer.modifiers)
                }
        )
        // A gesture the system takes away ends too.
        .onChange(of: held) { _, held in
            guard !held, active else { return }
            active = false
            action(.ended, last, MacPointer.modifiers)
        }
    }
}

extension View {
    /// A click on this view, with the modifier keys it was made with.
    func macClick(_ action: @escaping (NSEvent.ModifierFlags) -> Void) -> some View {
        onTapGesture { action(MacPointer.modifiers) }
    }

    /// A click and where it landed, in the view's own space, with the modifier keys.
    func macClickAt(_ action: @escaping (CGPoint, NSEvent.ModifierFlags) -> Void) -> some View {
        gesture(SpatialTapGesture(coordinateSpace: .local).onEnded { action($0.location, MacPointer.modifiers) })
    }

    /// A click and where it landed, in the view's own space, beside a click a subview takes.
    func macPointClick(_ action: @escaping (CGPoint) -> Void) -> some View {
        simultaneousGesture(SpatialTapGesture(coordinateSpace: .local).onEnded { action($0.location) })
    }

    /// A drag: where it is and where it began, in the view's own space, with the keys.
    func macMarquee(_ action: @escaping (PressState, (now: CGPoint, start: CGPoint), NSEvent.ModifierFlags) -> Void) -> some View {
        modifier(PressAndMove(minimumDistance: 3, action: action))
    }

    /// A press from its first moment, held and moved: where it is, in the view's own space, with the keys.
    func macPress(_ action: @escaping (PressState, CGPoint, NSEvent.ModifierFlags) -> Void) -> some View {
        modifier(PressAndMove(minimumDistance: 0) { state, at, flags in action(state, at.now, flags) })
    }
}
