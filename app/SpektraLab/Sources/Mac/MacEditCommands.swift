//  MacEditCommands.swift — the Mac's Edit menu: Cut, Copy, Paste, Delete, Select All, where ⌘C and ⌘V are
//  Copy and Paste Settings unless a field has the keys (the owner, 2026-11-05: "cmd + c would enter the
//  current copy settings clipboard, and cmd + v would paste the settings").
//
//  Why the group is replaced and not left to the responder chain: the pages are SwiftUI's, and nothing in the chain
//  from a page's hosting view up answers copy: and paste: for the app (measured 2026-11-05, `--clipboard-check`). The
//  same shape as Undo's (`DevelopMenuCommands`): the menu's item decides at the press —
//
//  1. a window of AppKit's own in front (a save or open panel, an alert's field: `MacAppKitEdit`): the system's
//     nil-targeted action, as the system's item sends it, and never the settings (the review, 2026-11-05: ⌘V there
//     could have pasted the settings onto the pictures chosen behind the panel);
//  2. a field being edited (`MacShortcutRegistry.typing`: a text field or view, a numeric field
//     committing, a search), or a selection that can be copied (`copiesSelection`: selectable text):
//     the same, so its ⌘C, ⌘V, ⌘X and ⌘A are what they always were;
//  3. with none, the page's registration on that key (`MacKeySpec.standard`); with no registration,
//     the chain again.
//
//  The items are never greyed, as Undo's are not: the menu validated a greyed item against the page as
//  it was a key press earlier.

import AppKit
import SwiftUI

struct MacEditCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .pasteboard) {
            Button(L("Cut")) { Self.send(#selector(NSText.cut(_:))) }
                .keyboardShortcut("x", modifiers: .command)
            Button(L("Copy")) { Self.edit(#selector(NSText.copy(_:))) }
                .keyboardShortcut("c", modifiers: .command)
            Button(L("Paste")) { Self.edit(#selector(NSText.paste(_:))) }
                .keyboardShortcut("v", modifiers: .command)
            Button(L("Paste and Match Style")) { Self.send(#selector(NSTextView.pasteAsPlainText(_:))) }
                .keyboardShortcut("v", modifiers: [.command, .option, .shift])
            Button(L("Delete")) { Self.send(#selector(NSText.delete(_:))) }
            Button(L("Select All")) { Self.edit(#selector(NSText.selectAll(_:))) }
                .keyboardShortcut("a", modifiers: .command)
        }
    }

    /// Edit's `action` as the Mac means it now (the three steps above). Whether anything took it.
    @MainActor @discardableResult static func edit(_ action: Selector) -> Bool {
        if MacAppKitEdit.owns { trace(action, "appkit"); return send(action) }
        let registry = MacShortcutRegistry.shared
        if !registry.typing, !copiesSelection(action), registry.canPerformStandard(action) {
            trace(action, "registry")
            registry.performStandard(action)
            return true
        }
        trace(action, "chain")
        return send(action)
    }

    /// `--key-trace`: where an Edit action went.
    private static func trace(_ action: Selector, _ way: String) {
        #if DEBUG
        if CommandLine.arguments.contains("--key-trace") { NSLog("[edit] %@ → %@", NSStringFromSelector(action), way) }
        #endif
    }

    /// The system's own action, down the responder chain from the key window's first responder (a field's).
    @MainActor @discardableResult static func send(_ action: Selector) -> Bool {
        NSApplication.shared.sendAction(action, to: nil, from: nil)
    }

    /// Copy with something selected that copies (the review, 2026-11-05: a path selected in Info's rows,
    /// `.textSelection(.enabled)`).
    @MainActor static func copiesSelection(_ action: Selector) -> Bool {
        guard action == #selector(NSText.copy(_:)) else { return false }
        return copier != nil
    }

    /// The first responder in the chain that has text selected and copies it.
    @MainActor static var copier: NSResponder? {
        var r = NSResponder.spkFirstResponder
        var steps = 0
        while let here = r, steps < 64 {
            if let text = here as? NSText { return text.selectedRange.length > 0 ? text : nil }
            if let text = here as? NSTextInputClient, here.responds(to: #selector(NSText.copy(_:))) {
                let range = text.selectedRange()
                if range.location != NSNotFound, range.length > 0 { return here }
            }
            r = here.nextResponder
            steps += 1
        }
        return nil
    }
}

/// Whether a window of AppKit's own has the keys, and the event under way.
@MainActor
enum MacAppKitEdit {
    /// The key window is none of the app's pages' (a save or open panel, an alert). False with no key window (the app
    /// in the background), where nothing AppKit's could be typing.
    static var owns: Bool { owns(NSApplication.shared.keyWindow) }

    /// Whether AppKit has the keys when `window` is the key window (the rule above, for any window).
    static func owns(_ window: NSWindow?) -> Bool {
        guard let window, window !== MacPointer.mainWindow else { return false }
        return window is NSSavePanel || (window.parent == nil && !MacShortcutRegistry.shared.answers(in: window))
    }

    /// The event being handled is a key held down repeating. A menu's key equivalent fires on each repeat, so ⌘V held
    /// for a moment would paste again and again.
    static var isKeyRepeat: Bool {
        guard let event = NSApplication.shared.currentEvent, event.type == .keyDown || event.type == .keyUp else { return false }
        return event.isARepeat
    }

    #if DEBUG
    /// This app made active, then `window` made key: a driver's way to give a panel the keys while the check's copy of
    /// the app is not in front.
    static func debugActivate(_ window: NSWindow?) {
        NSApplication.shared.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        NSLog("[panel] activated: %@", keyWindowFacts.description)
    }

    /// Every window of the app: its class, its first responder's, whether AppKit would have the keys were it key.
    static var windowFacts: [String] {
        NSApplication.shared.windows.map { w in
            let first = w.firstResponder.map { String(describing: type(of: $0)) } ?? "none"
            return "\(type(of: w)) first=\(first) visible=\(w.isVisible) appkit=\(owns(w))"
        }
    }

    /// What a check says of the window that has the keys: its class, and its first responder's.
    static var keyWindowFacts: [String: String] {
        guard let key = NSApplication.shared.keyWindow else { return ["key": "none"] }
        return ["key": String(describing: type(of: key)),
                "first": key.firstResponder.map { String(describing: type(of: $0)) } ?? "none", "appkit_owns": "\(owns)"]
    }
    #endif
}
