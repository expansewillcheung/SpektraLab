//  MacLightTableMenu.swift — a right click on a film on the Mac's Light Table (2026-10-24).
//
//  The owner: "the user should be able to right-click on images to rotate, take it down, but no 'change
//  format' or delete in the right-click menu." The website's film menu, without its 更改画幅… and 片边:
//
//      Rotate Right      R
//      Rotate Left      ⇧R
//      ─────────────────
//      Take Off          ⌫
//
//  - On a film only: the empty table has no menu. The film right-clicked is chosen first, as on the website;
//    a film the Click tool holds is put down where it is before its menu opens.
//  - An `NSMenu` the table's view gives for a right click or a ⌃-click (`LightTableMetalView.menu(for:)`). Each item
//    shows its key the way the website's shows its `kbd`; the same keys work on the chosen film without the menu
//    (the page's own keys).
//  - Take Off is the page's own, with its Undo (6 s, the status line's pill); nothing is deleted.

import AppKit

@MainActor
final class MacLightTableMenu: NSObject {
    /// What the page does with the film (its own functions: Take Off offers Undo).
    struct Actions {
        var rotateRight: (UUID) -> Void
        var rotateLeft: (UUID) -> Void
        var takeOff: (UUID) -> Void
    }

    private weak var view: LightTableMetalView?
    private let actions: Actions
    /// The film the menu last opened on.
    private(set) var film: UUID?

    init(view: LightTableMetalView, actions: Actions) {
        self.view = view
        self.actions = actions
        super.init()
        view.contextMenu = self
    }

    /// The menu at a view point: nil off a film.
    func menu(at p: CGPoint) -> NSMenu? {
        guard let view else { return nil }
        let c = view.controller
        c.putDown()
        guard let id = c.film(at: p) else { film = nil; return nil }
        film = id
        c.select(id)
        let menu = NSMenu()
        menu.addItem(item(L("Rotate Right"), "rotate.right", #selector(rotateRight(_:)), key: "r"))
        menu.addItem(item(L("Rotate Left"), "rotate.left", #selector(rotateLeft(_:)), key: "r", [.shift]))
        menu.addItem(.separator())
        menu.addItem(item(L("Take Off"), "minus.circle", #selector(takeOff(_:)), key: "\u{8}"))      // ⌫
        return menu
    }

    private func item(_ title: String, _ symbol: String, _ action: Selector, key: String,
                      _ modifiers: NSEvent.ModifierFlags = []) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.keyEquivalentModifierMask = modifiers
        i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        i.target = self
        return i
    }

    @objc private func rotateRight(_ sender: Any?) { if let film { actions.rotateRight(film) } }
    @objc private func rotateLeft(_ sender: Any?) { if let film { actions.rotateLeft(film) } }
    @objc private func takeOff(_ sender: Any?) { if let film { actions.takeOff(film) } }
}
