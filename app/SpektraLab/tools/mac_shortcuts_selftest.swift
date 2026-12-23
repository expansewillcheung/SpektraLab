import SwiftUI
import AppKit

// Compile the production registry with minimal page/focus stand-ins; this exercises ownership,
// modifier identity, what a pressed key is read as, and dispatch guards, independently of the live key monitor.
func L(_ text: String) -> String { text }
@MainActor enum MacKeyFocus {
    static var editingField: NSView? { nil }
    static func cancelEditing() { endEditing() }
    static var commitEditing: (() -> Void)?
    static func endEditing() { MacLibraryBrowser.shared.typing = false }
}
@MainActor final class MacLibraryBrowser {
    static let shared = MacLibraryBrowser()
    var typing = false
}
@MainActor enum MacPointer { static weak var mainWindow: NSWindow? }
@MainActor final class WindowCovers { static let shared = WindowCovers(); var stack: [Int] = [] }
private struct CoverLevelKey: EnvironmentKey { static let defaultValue = 0 }
extension EnvironmentValues {
    var coverLevel: Int { get { self[CoverLevelKey.self] } set { self[CoverLevelKey.self] = newValue } }
}

@main struct ShortcutSelftest {
    @MainActor static func main() async {
        let registry = MacShortcutRegistry()
        var failures: [String] = []
        var hits: [String] = []
        func expect(_ value: Bool, _ name: String) {
            print("\(value ? "PASS" : "FAIL") \(name)")
            if !value { failures.append(name) }
        }
        func command(_ input: String, _ flags: NSEvent.ModifierFlags = []) -> MacKeySpec {
            MacKeySpec(input: input, flags: flags)
        }
        let oldPage = UUID(), newPage = UUID()
        let zero = MacKeySpec(input: "0")
        registry.register(oldPage, entry: .init(specs: [zero], title: "Rating", enabled: true, action: { hits.append("rating") }))
        registry.register(newPage, entry: .init(specs: [zero], title: "Fit", enabled: true, action: { hits.append("fit") }))
        registry.unregister(oldPage)
        registry.perform(command("0"))
        expect(hits == ["fit"], "outgoing page cannot unregister replacement's 0 key")
        registry.unregister(newPage)
        expect(!registry.canPerform(command("0")), "removed page leaves no stale 0 command")
        let rating = UUID(), fit = UUID()
        registry.register(rating, entry: .init(specs: [zero], title: "Rating", enabled: false, action: { hits.append("rating") }))
        registry.register(fit, entry: .init(specs: [zero], title: "Fit", enabled: true, action: { hits.append("fit") }))
        registry.perform(command("0"))
        registry.unregister(fit)
        expect(hits == ["fit", "fit"] && !registry.canPerform(command("0")), "table fit never falls through to disabled shell ratings")
        registry.register(rating, entry: .init(specs: [zero], title: "Rating", enabled: true, action: { hits.append("rating") }))
        registry.perform(command("0"))
        expect(hits.last == "rating", "shell ratings resume after table leaves")
        let lower = UUID(), shifted = UUID(), modified = UUID()
        registry.register(lower, entry: .init(specs: [.init(input: "r")], title: "Right", enabled: true, action: { hits.append("right") }))
        registry.register(shifted, entry: .init(specs: [.init(input: "r", flags: .shift)], title: "Left", enabled: true, action: { hits.append("left") }))
        registry.register(modified, entry: .init(specs: [.init(input: "r", flags: [.command, .option])], title: "Modified", enabled: true, action: { hits.append("modified") }))
        registry.perform(command("r")); registry.perform(command("r", .shift)); registry.perform(command("r", [.command, .option]))
        expect(Array(hits.suffix(3)) == ["right", "left", "modified"], "plain, shifted and command-option keys remain distinct")
        let count = hits.count
        MacLibraryBrowser.shared.typing = true
        registry.perform(command("0")); registry.perform(command("r", .shift))
        expect(hits.count == count && registry.keys.isEmpty && !registry.canPerform(command("r")), "typing blocks dispatch, command enumeration and menu validation")
        MacLibraryBrowser.shared.typing = false
        registry.register(lower, entry: .init(specs: [.init(input: "r")], title: "Updated", enabled: true, action: { hits.append("updated") }))
        registry.perform(command("r"))
        expect(hits.last == "updated", "existing owner uses latest action after a state update")
        let zoom = UUID()
        registry.register(zoom, entry: .init(specs: MacShortcut.zoomIn.bindings, title: "Zoom", enabled: true, action: { hits.append("zoom") }))
        registry.perform(command("+", .command)); registry.perform(command("=", .command))
        expect(Array(hits.suffix(2)) == ["zoom", "zoom"], "canonical shortcut and keyboard-layout alias dispatch the same action")
        expect(Set(MacShortcut.column.bindings).isDisjoint(with: MacShortcut.browser.bindings), "approved Browser and column bindings do not collide")
        // PRD-G: Capture One's F2 New Variant and F3 Clone Variant, and no other binding of the app's on either key.
        let variantKeys = Set(MacShortcut.newVariant.bindings + MacShortcut.cloneVariant.bindings)
        let others = MacShortcut.allCases.filter { $0 != .newVariant && $0 != .cloneVariant }.flatMap(\.bindings)
        expect(MacShortcut.newVariant.bindings == [MacKeySpec(input: MacKeySpec.f2)] && MacShortcut.cloneVariant.bindings == [MacKeySpec(input: MacKeySpec.f3)]
               && variantKeys.isDisjoint(with: others), "F2 is New Variant, F3 Clone Variant, and nothing else has either")
        let ours = MacShortcut.previousSettings.bindings + MacShortcut.exportAgain.bindings
        expect(Set(ours).count == 2 && Set(ours).isDisjoint(with: MacShortcut.allCases.filter { $0 != .previousSettings && $0 != .exportAgain }.flatMap(\.bindings)),
               "Apply Previous Settings and Export with Last Settings have keys of their own")
        let variant = UUID()
        registry.register(variant, entry: .init(specs: MacShortcut.newVariant.bindings, title: "New Variant", enabled: true, action: { hits.append("new variant") }))
        registry.perform(command(MacKeySpec.f2))
        expect(hits.last == "new variant" && registry.keys.contains { $0.input == MacKeySpec.f2 && $0.flags.isEmpty },
               "F2 with no modifier reaches New Variant, and is one of the keys the window answers")
        registry.unregister(variant)
        // The menu lists a registration once, by its canonical key, and a chosen item is that registration's.
        let listed = registry.menuKeys
        expect(Set(listed.map(\.owner)).count == listed.count && Set(listed.map(\.key)).count == listed.count,
               "menu items have a registration and a key each of their own")
        expect(listed.filter { $0.title == "Zoom" }.map(\.key) == [MacKeySpec(input: "+", flags: .command)], "an alias is not listed")
        registry.perform(owner: zoom)
        expect(hits.last == "zoom", "a chosen menu item runs its registration")
        // A registration answers in its own window, and never under a cover.
        let covered = UUID(), window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
        MacPointer.mainWindow = window
        registry.register(covered, entry: .init(specs: [.init(input: "q")], title: "Page", enabled: true, action: {}, window: window, coverLevel: 0))
        let open = registry.canPerform(command("q"), in: window)
        WindowCovers.shared.stack = [1]
        let under = registry.canPerform(command("q"), in: window)
        WindowCovers.shared.stack = []
        expect(open && !under, "a page under a cover has no keys")
        registry.unregister(covered)
        MacPointer.mainWindow = nil
        let page = UUID()
        registry.register(page, entry: .init(specs: [.init(input: MacKeySpec.escape)], title: "Cancel",
                                            enabled: true, action: { hits.append("cancel") }, allowsDuringTextEditing: true))
        MacLibraryBrowser.shared.typing = true
        expect(registry.canPerform(command(MacKeySpec.escape)) && !registry.canPerform(command("0")),
               "page Cancel remains available while typing without enabling rating keys")
        registry.perform(command(MacKeySpec.escape))
        try? await Task.sleep(for: .milliseconds(10))
        expect(hits.last == "cancel" && !MacLibraryBrowser.shared.typing, "Cancel ends field editing before invoking the page action")
        registry.unregister(page)
        // ⌘C and ⌘V are Copy and Paste Settings (2026-11-05), and Edit's Copy and Paste own those keys: the
        // registry answers them by the standard selectors, so a field being edited keeps its own.
        let copy = UUID(), choosing = UUID(), paste = UUID()
        registry.register(copy, entry: .init(specs: MacShortcut.copy.bindings, title: "Copy", enabled: true, action: { hits.append("copy") }))
        registry.register(choosing, entry: .init(specs: MacShortcut.copyChoosing.bindings, title: "Copy…", enabled: true, action: { hits.append("sheet") }))
        registry.register(paste, entry: .init(specs: MacShortcut.paste.bindings, title: "Paste", enabled: true, action: { hits.append("paste") }))
        expect(MacShortcut.copy.bindings == [MacKeySpec(input: "c", flags: .command)]
               && MacShortcut.copyChoosing.bindings == [MacKeySpec(input: "c", flags: [.command, .shift])]
               && MacShortcut.paste.bindings == [MacKeySpec(input: "v", flags: .command), MacKeySpec(input: "v", flags: [.command, .shift])],
               "⌘C copies, ⇧⌘C asks on the sheet, ⌘V and ⇧⌘V paste")
        expect(MacKeySpec.standard(for: #selector(NSText.copy(_:))) == command("c", .command)
               && MacKeySpec.standard(for: #selector(NSText.paste(_:))) == command("v", .command),
               "⌘C and ⌘V go by Edit's copy: and paste:")
        let rows = registry.menuKeys
        expect(!rows.contains { $0.owner == copy } && rows.first { $0.owner == paste }?.key == command("v", [.command, .shift]),
               "the menu lists neither on Edit's keys: Paste by ⇧⌘V, Copy not at all")
        registry.performStandard(#selector(NSText.copy(_:)))
        registry.performStandard(#selector(NSText.paste(_:)))
        registry.perform(command("c", [.command, .shift])); registry.perform(command("v", [.command, .shift]))
        expect(Array(hits.suffix(4)) == ["copy", "paste", "sheet", "paste"], "Edit's Copy and Paste reach the settings; the shifted keys too")
        let before = hits.count
        MacLibraryBrowser.shared.typing = true
        expect(!registry.canPerformStandard(#selector(NSText.copy(_:))) && !registry.canPerformStandard(#selector(NSText.paste(_:))),
               "while a field is edited Copy and Paste are not the settings'")
        registry.performStandard(#selector(NSText.copy(_:))); registry.performStandard(#selector(NSText.paste(_:)))
        expect(hits.count == before, "and a field's ⌘C and ⌘V copy and paste nothing of a picture's")
        MacLibraryBrowser.shared.typing = false
        registry.unregister(copy)
        expect(!registry.canPerformStandard(#selector(NSText.copy(_:))) && registry.canPerformStandard(#selector(NSText.paste(_:))),
               "with no Copy Settings registered Edit's Copy is left alone")
        // The mask tools' plain keys (MASKS-SPEC §8, `MaskKey`): bound to nothing else of the app's; plain (no ⌘ or ⌃);
        // ⇧[ and ⇧] reach Softer and Harder however the layout spells them, and plain [ ] Smaller and Larger; ⌥M is
        // not M; none while a field is edited; Esc too.
        let maskSpecs = MaskKey.allCases.flatMap(\.specs)
        let appSpecs = Set(MacShortcut.allCases.flatMap(\.bindings))
        expect(Set(maskSpecs).isDisjoint(with: appSpecs) && Set(maskSpecs).count == maskSpecs.count,
               "the mask keys collide with no binding of the app's, nor with each other")
        expect(maskSpecs.allSatisfy { $0.flags.intersection([.command, .control]).isEmpty }, "the mask keys are plain (⇧ and ⌥ at most)")
        var owners: [MaskKey: UUID] = [:]
        for key in MaskKey.allCases {
            let o = UUID(); owners[key] = o
            registry.register(o, entry: .init(specs: key.specs, title: key.title, enabled: true, action: { hits.append("\(key)") }))
        }
        for (cmd, want) in [(command("["), "smaller"), (command("]"), "larger"), (command("{", .shift), "softer"), (command("[", .shift), "softer"),
                            (command("}", .shift), "harder"), (command("]", .shift), "harder"), (command("m"), "showMask"),
                            (command("m", .option), "maskAlone"), (command("µ", .option), "maskAlone"), (command("b"), "brush"),
                            (command("e"), "eraser"), (command(MacKeySpec.escape), "putDown")] {
            registry.perform(cmd)
            expect(hits.last == want, "\(cmd.input) with \(cmd.flags.rawValue) reaches \(want) (\(hits.last ?? "nothing"))")
        }
        // What a pressed key is read as (US layout but the last, Russian): the first reading with a registration acts.
        func read(_ alone: String, _ shifted: String, _ command: String, _ flags: NSEvent.ModifierFlags) -> [MacKeySpec] {
            MacKeySpec.readings(alone: alone, shifted: shifted, command: command, typed: alone, flags: flags)
        }
        for (readings, want) in [(read("[", "{", "[", .shift), "softer"), (read("]", "}", "]", .shift), "harder"), (read("[", "{", "[", []), "smaller"),
                                 (read("m", "M", "m", .option), "maskAlone"), (read("m", "M", "m", []), "showMask")] {
            if let spec = readings.first(where: { registry.canPerform($0) }) { registry.perform(spec) }
            expect(hits.last == want, "a press read as \(readings.map(\.input)) reaches \(want)")
        }
        expect(read("r", "R", "r", .shift) == [command("r", .shift)], "⇧R is never read as R")
        expect(read("8", "*", "8", .shift).contains(command("*")), "⇧8 is read as *")
        expect(read("с", "С", "c", .command).contains(command("c", .command)), "⌘С of another script is read as ⌘C")
        let beforeTyping = hits.count
        MacLibraryBrowser.shared.typing = true
        for key in MaskKey.allCases { for spec in key.specs { registry.perform(command(spec.input, spec.flags)) } }
        expect(hits.count == beforeTyping && !registry.keys.contains { c in maskSpecs.contains { $0.input == c.input && $0.flags == c.flags } },
               "no mask key acts while a field is edited, and none is offered to the menu then")
        MacLibraryBrowser.shared.typing = false
        for o in owners.values { registry.unregister(o) }
        // ⌫: the layer's (registered by the page) answers while the Curve's Delete Point is not registered or disabled;
        // the registry answers with the last enabled registration, so a disabled one after it takes nothing.
        let layerDelete = UUID(), curveDelete = UUID()
        registry.register(layerDelete, entry: .init(specs: [.init(input: MacKeySpec.delete)], title: "Delete Layer", enabled: true, action: { hits.append("layer") }))
        registry.register(curveDelete, entry: .init(specs: [.init(input: MacKeySpec.delete)], title: "Delete Point", enabled: false, action: { hits.append("point") }))
        registry.perform(command(MacKeySpec.delete))
        expect(hits.last == "layer", "⌫ with no curve point chosen is the layer's")
        registry.unregister(layerDelete); registry.unregister(curveDelete)

        print("shortcut selftest: \(failures.count) failures")
        exit(failures.isEmpty ? 0 : 1)
    }
}
