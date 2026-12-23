//  WindowCover.swift — a page over the whole window: Import, Export, Culling, the crop.
//
//  macOS has no full-screen cover. A page that asks for one (`windowCover`) hands it to the window's root, which draws
//  the covers in the order they came, over everything else (`windowCoverHost`, once, on `RootView`). What is under a
//  cover stays mounted and keeps its state, and takes no pointer.
//
//  A cover closes by its item becoming nil, as before: `\.dismiss` is the presenter's and does not close one.

import SwiftUI

@MainActor @Observable
final class WindowCovers {
    static let shared = WindowCovers()

    struct Cover: Identifiable {
        let id: UUID
        let content: AnyView
    }
    private(set) var stack: [Cover] = []

    func show(_ id: UUID, _ content: AnyView) {
        if let at = stack.firstIndex(where: { $0.id == id }) { stack[at] = Cover(id: id, content: content) }
        else { stack.append(Cover(id: id, content: content)) }
    }
    func hide(_ id: UUID) { stack.removeAll { $0.id == id } }
}

extension EnvironmentValues {
    /// How many covers this view stands on: 0 on the window's own pages, 1 in the first cover. A view that watches the
    /// window's events itself takes them only while this is `WindowCovers.shared.stack.count`.
    var coverLevel: Int {
        get { self[CoverLevelKey.self] }
        set { self[CoverLevelKey.self] = newValue }
    }
}
private struct CoverLevelKey: EnvironmentKey { static let defaultValue = 0 }

private struct WindowCoverPresenter<Item: Identifiable, Page: View>: ViewModifier {
    @Binding var item: Item?
    let page: (Item) -> Page
    /// One per item shown, so a new item is a new page.
    @State private var shown: UUID?

    func body(content: Content) -> some View {
        content
            .onChange(of: item?.id, initial: true) { _, _ in
                if let shown { WindowCovers.shared.hide(shown) }
                shown = nil
                guard let item else { return }
                let id = UUID()
                shown = id
                WindowCovers.shared.show(id, AnyView(page(item)))
            }
            .onDisappear {
                if let shown { WindowCovers.shared.hide(shown) }
                shown = nil
            }
            .onAppear {
                // Back on the screen with its item still set (a page popped from over it).
                guard shown == nil, let item else { return }
                let id = UUID()
                shown = id
                WindowCovers.shared.show(id, AnyView(page(item)))
            }
    }
}

private struct ShownFlag: Identifiable { let id = true }

extension View {
    func windowCover<Item: Identifiable, Page: View>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> Page) -> some View {
        modifier(WindowCoverPresenter(item: item, page: content))
    }

    func windowCover<Page: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Page) -> some View {
        modifier(WindowCoverPresenter(item: Binding(get: { isPresented.wrappedValue ? ShownFlag() : nil },
                                                    set: { if $0 == nil { isPresented.wrappedValue = false } }),
                                      page: { (_: ShownFlag) in content() }))
    }

    /// The window's root: draws the covers over this view.
    func windowCoverHost() -> some View { modifier(WindowCoverHost()) }
}

private struct WindowCoverHost: ViewModifier {
    @State private var covers = WindowCovers.shared

    func body(content: Content) -> some View {
        let stack = covers.stack
        ZStack {
            content
                .allowsHitTesting(stack.isEmpty)
                .accessibilityHidden(!stack.isEmpty)
            ForEach(Array(stack.enumerated()), id: \.element.id) { level, cover in
                cover.content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.background.ignoresSafeArea())
                    .contentShape(Rectangle())
                    .environment(\.coverLevel, level + 1)
                    .allowsHitTesting(level == stack.count - 1)
                    .accessibilityHidden(level != stack.count - 1)
                    .zIndex(Double(level + 1))
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.18), value: stack.map(\.id))
    }
}
