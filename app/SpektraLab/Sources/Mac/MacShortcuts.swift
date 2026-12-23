// MacShortcuts.swift — Capture One's shipped default keys, with the approved Mac conflicts resolved.
// The binding list owns keys; pages own actions. A registration belongs to a view, so an outgoing page
// cannot unregister its replacement's key. Plain and shift-only commands use the same path as
// command-modified commands.
//
// One local key-down monitor (`MacKeyMonitor`) is the only way a registered key acts: it hears a key before
// the field, the menu bar and SwiftUI do, gives it to the newest enabled registration of the window that has
// the keys, and lets it by where there is none. The "Keyboard Shortcuts" menu (`MacShortcutMenu`) lists the
// same registrations and takes no key of its own, so nothing fires twice. ⌘A, ⌘C and ⌘V are the Edit menu's
// (`MacKeySpec.standard`, `MacEditCommands`) and the monitor leaves them to it.
import SwiftUI
import AppKit

enum MacShortcut: String, CaseIterable {
    case browser, column, grid, crop, lightTable, compare, copy, copyChoosing, paste, reset, export
    case selectAll, selectNone, invert, previous, next, first, last, filters
    case libraryTab, filtersTab, infoTab, fit, actualSize, zoomIn, zoomOut, fullScreen
    case tableDrag, tableClick, tableLoupe, tableFit, tableActual, tableZoomIn, tableZoomOut
    case tableRight, tableLeft
    case red, yellow, green
    case original
    case newVariant, cloneVariant
    case previousSettings, exportAgain

    var bindings: [MacKeySpec] {
        func k(_ input: String, _ flags: NSEvent.ModifierFlags = []) -> MacKeySpec { MacKeySpec(input: input, flags: flags) }
        switch self {
        case .original: return [k(" ")]
        // Capture One's own on the Mac (PRD-G §3; its support pages, 2026-11-13). Delete Variant has none there.
        case .newVariant: return [k(MacKeySpec.f2)]
        case .cloneVariant: return [k(MacKeySpec.f3)]
        // The app's own two (2026-12-22): ⌥⌘P for Previous, and Export's key with ⌥, for export without the page.
        case .previousSettings: return [k("p", [.command, .option])]
        case .exportAgain: return [k("d", [.command, .option, .shift])]
        case .red: return [k("-")]
        case .yellow: return [k("*")]
        case .green: return [k("+")]
        case .browser: return [k("b", .command), k("b", [.command, .option])]
        case .column: return [k("t", .command), k("s", [.command, .control])]
        case .grid: return [k("g")]
        case .crop: return [k("c")]
        case .lightTable: return [k("p")]
        case .compare: return [k("y")]
        // ⌘C and ⌘V are the clipboard's (the owner, 2026-11-05: "cmd + c would enter the current copy
        // settings clipboard, and cmd + v would paste the settings"); ⇧⌘C, which was Copy Settings, now
        // opens the Copy Settings sheet to choose the groups first (in Capture One ⇧⌘C copies at once and
        // its Adjustments Clipboard tool chooses the groups; this app's sheet is that choice), and ⇧⌘V
        // stays Paste's alias.
        case .copy: return [k("c", .command)]
        case .copyChoosing: return [k("c", [.command, .shift])]
        case .paste: return [k("v", .command), k("v", [.command, .shift])]
        case .reset: return [k("r", .command)]
        case .export: return [k("d", [.command, .shift])]
        case .selectAll: return [k("a", .command)]
        case .selectNone: return [k("a", [.command, .shift])]
        case .invert: return [k("i", .command)]
        case .previous: return [k(MacKeySpec.leftArrow, .command)]
        case .next: return [k(MacKeySpec.rightArrow, .command)]
        case .first: return [k(MacKeySpec.home, .command)]
        case .last: return [k(MacKeySpec.end, .command)]
        case .filters: return [k("f", [.command, .shift])]
        case .libraryTab: return [k("1", [.command, .option]), k("1", .command)]
        case .filtersTab: return [k("2", [.command, .option]), k("2", .command)]
        case .infoTab: return [k("3", [.command, .option]), k("3", .command)]
        case .fit: return [k(",")]
        case .actualSize: return [k(".")]
        case .zoomIn: return [k("+", .command), k("=", .command)]
        case .zoomOut: return [k("-", .command)]
        case .fullScreen: return [k("f")]
        case .tableDrag: return [k("h"), k("d")]
        case .tableClick: return [k("v"), k("c")]
        case .tableLoupe: return [k("p"), k("l")]
        case .tableFit: return [k(","), k("0")]
        case .tableActual: return [k("."), k("1")]
        case .tableZoomIn: return [k("+", .command), k("=", .command), k("="), k("+")]
        case .tableZoomOut: return [k("-", .command), k("-")]
        case .tableRight: return [k("r", [.command, .option]), k("r")]
        case .tableLeft: return [k("l", [.command, .option]), k("r", .shift)]
        }
    }

    var title: String {
        switch self {
        case .original: L("Original")
        case .newVariant: L("New Variant")
        case .cloneVariant: L("Clone Variant")
        case .previousSettings: L("Apply Previous Settings")
        case .exportAgain: L("Export with Last Settings")
        case .red: L("Red")
        case .yellow: L("Yellow")
        case .green: L("Green")
        case .browser: L("Browser")
        case .column: L("Sidebar")
        case .grid: L("Grid")
        case .crop: L("Crop")
        case .lightTable: L("Light Table")
        case .compare: L("Compare")
        case .copy: L("Copy Settings")
        case .copyChoosing: L("Copy Settings…")
        case .paste: L("Paste Settings")
        case .reset: L("Reset")
        case .export: L("Export")
        case .selectAll: L("Select All")
        case .selectNone: L("Select None")
        case .invert: L("Invert Selection")
        case .previous: L("Previous photo")
        case .next: L("Next photo")
        case .first: L("First Image")
        case .last: L("Last Image")
        case .filters, .filtersTab: L("Filters")
        case .libraryTab: L("Library")
        case .infoTab: L("Info")
        case .fit, .tableFit: L("Fit")
        case .actualSize, .tableActual: L("Actual Size")
        case .zoomIn, .tableZoomIn: L("Zoom In")
        case .zoomOut, .tableZoomOut: L("Zoom Out")
        case .fullScreen: L("Full Screen")
        case .tableDrag: L("Drag")
        case .tableClick: L("Click")
        case .tableLoupe: L("Loupe")
        case .tableRight: L("Rotate Right")
        case .tableLeft: L("Rotate Left")
        }
    }

    // The scene owns Import; ⌘I now belongs to Invert Selection.
    static let importKey: KeyEquivalent = "i"
    static let importModifiers: EventModifiers = [.command, .shift]
}

/// **The mask tools' plain keys** (design/masks/MASKS-SPEC.md §8): the develop page's, registered while a single
/// photograph's 图层 panel takes masks (`PadDevelopPage.maskKeys`), each enabled under the page's free-keys conditions
/// and none while a field is edited (no `allowsDuringTextEditing`: a slider's number box and a row being renamed keep
/// their keys, trap 32). Free on the Mac before them (read 2026-11-12): M, B, E, [ and ] were bound nowhere.
///
/// `[` and `]` with ⇧: a US layout sends `{` `}` with the shift flag; a layout whose shifted key is something else
/// sends the unshifted input with the flag. Both spellings are registered with the shift flag, and `{` `}` bare too (an
/// event whose flags the system has folded into the character). ⌥M: `m` with the option flag, and `µ` (what ⌥M types
/// on a US layout) with it.
enum MaskKey: CaseIterable {
    case showMask, maskAlone, brush, eraser, smaller, larger, softer, harder, putDown

    var specs: [MacKeySpec] {
        func k(_ input: String, _ flags: NSEvent.ModifierFlags = []) -> MacKeySpec { MacKeySpec(input: input, flags: flags) }
        switch self {
        case .showMask: return [k("m")]
        case .maskAlone: return [k("m", .option), k("µ", .option)]
        case .brush: return [k("b")]
        case .eraser: return [k("e")]
        case .smaller: return [k("[")]
        case .larger: return [k("]")]
        case .softer: return [k("[", .shift), k("{", .shift), k("{")]
        case .harder: return [k("]", .shift), k("}", .shift), k("}")]
        case .putDown: return [k(MacKeySpec.escape)]
        }
    }

    var title: String {
        switch self {
        case .showMask: L("Show Mask")
        case .maskAlone: L("Show Mask Alone")
        case .brush: L("Brush")
        case .eraser: L("Eraser")
        case .smaller: L("Smaller Brush")
        case .larger: L("Larger Brush")
        case .softer: L("Softer Brush")
        case .harder: L("Harder Brush")
        case .putDown: L("Put the Tool Down")
        }
    }
}

struct MacShortcutButton: View {
    let shortcut: MacShortcut
    var enabled = true
    let action: () -> Void
    init(_ shortcut: MacShortcut, enabled: Bool = true, action: @escaping () -> Void) {
        self.shortcut = shortcut; self.enabled = enabled; self.action = action
    }
    var body: some View {
        MacKeyRegistration(specs: shortcut.bindings, title: shortcut.title, enabled: enabled, action: action)
            .frame(width: 0, height: 0).accessibilityHidden(true)
    }
}

/// Includes every modifier, not just Shift: ⌘← and ← are different commands.
struct MacKeySpec: Hashable {
    // The keys with no letter, as `NSEvent.charactersIgnoringModifiers` and `KeyEquivalent` write them.
    static let upArrow = "\u{F700}", downArrow = "\u{F701}", leftArrow = "\u{F702}", rightArrow = "\u{F703}"
    static let f2 = "\u{F705}", f3 = "\u{F706}"
    static let home = "\u{F729}", end = "\u{F72B}", pageUp = "\u{F72C}", pageDown = "\u{F72D}"
    static let escape = "\u{1B}", delete = "\u{8}", tab = "\t", returnKey = "\r", enter = "\u{3}"

    let input: String
    let flags: NSEvent.ModifierFlags
    init(input: String, flags: NSEvent.ModifierFlags = []) { self.input = input; self.flags = flags }
    init(_ key: KeyEquivalent, modifiers: EventModifiers) {
        // ⌫ is U+0008 to SwiftUI and U+007F to an event.
        input = Self.plain(String(key.character))
        var flags: NSEvent.ModifierFlags = []
        if modifiers.contains(.command) { flags.insert(.command) }
        if modifiers.contains(.option) { flags.insert(.option) }
        if modifiers.contains(.control) { flags.insert(.control) }
        if modifiers.contains(.shift) { flags.insert(.shift) }
        self.flags = flags
    }

    private static func plain(_ input: String) -> String { input == "\u{7F}" ? delete : input.lowercased() }

    /// What the key of `event` may be registered as, the likeliest first: the key alone with its modifiers (⇧[),
    /// what it types with ⇧ (`{` on a US layout, with the flag and folded into the character: + and * are typed
    /// so), and what the layout types with ⌘ where the key's own letter is of another script.
    static func readings(of event: NSEvent) -> [MacKeySpec] {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if let key = named[event.keyCode] { return [MacKeySpec(input: key, flags: flags)] }
        let alone = event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers ?? ""
        return readings(alone: alone, shifted: event.characters(byApplyingModifiers: .shift) ?? "",
                        command: event.characters(byApplyingModifiers: .command) ?? "",
                        typed: event.charactersIgnoringModifiers ?? "", flags: flags)
    }

    /// The keys with no letter, by their code: the same on every layout.
    private static let named: [UInt16: String] = [
        126: upArrow, 125: downArrow, 123: leftArrow, 124: rightArrow, 120: f2, 99: f3, 115: home, 119: end,
        116: pageUp, 121: pageDown, 53: escape, 51: delete, 48: tab, 36: returnKey, 76: enter, 49: " ",
    ]

    static func readings(alone: String, shifted: String, command: String, typed: String,
                         flags: NSEvent.ModifierFlags) -> [MacKeySpec] {
        var out: [MacKeySpec] = []
        func add(_ input: String, _ flags: NSEvent.ModifierFlags) {
            let spec = MacKeySpec(input: plain(input), flags: flags)
            if !input.isEmpty, !out.contains(spec) { out.append(spec) }
        }
        add(alone, flags)
        if alone.isEmpty { add(typed, flags) }
        if flags.contains(.shift), plain(shifted) != plain(alone) {
            add(shifted, flags)
            add(shifted, flags.subtracting(.shift))
        }
        if !alone.allSatisfy(\.isASCII) || flags.contains(.command) { add(command, flags) }
        return out
    }

    func hash(into h: inout Hasher) { h.combine(input); h.combine(flags.rawValue) }
    static func == (a: MacKeySpec, b: MacKeySpec) -> Bool { a.input == b.input && a.flags.rawValue == b.flags.rawValue }

    /// The keys the Edit menu owns — Select All, Copy, Paste — and the selector it stands for on each.
    /// The Edit menu's item takes the key, and gives it to the registration only when no field has
    /// the keys (`MacEditCommands.edit`); a field being edited has its own copy: and paste: as before.
    static let standard: [MacKeySpec: Selector] = [
        MacKeySpec(input: "a", flags: .command): #selector(NSText.selectAll(_:)),
        MacKeySpec(input: "c", flags: .command): #selector(NSText.copy(_:)),
        MacKeySpec(input: "v", flags: .command): #selector(NSText.paste(_:)),
    ]
    /// The spec a standard edit action stands for (`MacEditCommands`' way into the registry).
    static func standard(for action: Selector) -> MacKeySpec? { standard.first { $0.value == action }?.key }
}

@MainActor
final class MacShortcutRegistry {
    static let shared = MacShortcutRegistry()

    struct Entry {
        var specs: [MacKeySpec]
        var title: String
        var enabled: Bool
        var action: () -> Void
        var allowsDuringTextEditing = false
        /// The window the registering view is in; nil (a check's), any.
        weak var window: NSWindow?
        /// The covers the view stands on (`\.coverLevel`); nil (a check's), any.
        var coverLevel: Int?
    }
    private var entries: [UUID: Entry] = [:]
    private var order: [UUID] = []

    func register(_ owner: UUID, entry: Entry) {
        let previous = entries[owner]
        if previous == nil { order.append(owner) }
        entries[owner] = entry
        #if DEBUG
        if previous == nil, CommandLine.arguments.contains("--key-trace") {
            NSLog("[key-registry] registered %@ enabled %d count %d", entry.title, entry.enabled, entries.count)
        }
        #endif
    }
    func unregister(_ owner: UUID) {
        entries[owner] = nil
        order.removeAll { $0 == owner }
    }

    /// The window whose registrations answer now: the key window, or the window a popover without keys of its own
    /// hangs from. A sheet answers for itself: the page under it does not.
    private func answering(_ window: NSWindow?) -> NSWindow? {
        guard let window else { return nil }
        if window.sheetParent == nil, let parent = window.parent, !entries.values.contains(where: { $0.window === window }) { return parent }
        return window
    }

    /// Whether `entry` is on the page in front of `window`: never one under a cover.
    private func inFront(_ entry: Entry, of window: NSWindow?) -> Bool {
        guard let own = entry.window else { return true }
        guard own === window else { return false }
        return own !== MacPointer.mainWindow || entry.coverLevel == nil || entry.coverLevel == WindowCovers.shared.stack.count
    }

    private var keyWindow: NSWindow? { NSApplication.shared.keyWindow ?? MacPointer.mainWindow }

    private func entry(for spec: MacKeySpec, in window: NSWindow?) -> Entry? {
        order.reversed().compactMap { entries[$0] }.first { $0.enabled && $0.specs.contains(spec) && inFront($0, of: window) }
    }

    /// Whether any page of the app's is in `window` (never so for AppKit's panels and alerts).
    func answers(in window: NSWindow?) -> Bool {
        guard let window else { return false }
        return entries.values.contains { $0.window === window }
    }

    #if DEBUG
    /// Every registration of a plain key, newest first: its title and whether it is enabled (`--masks-check`'s keys).
    func registrations(of input: String) -> [String] {
        order.reversed().compactMap { entries[$0] }.filter { $0.specs.contains { $0.input == input && $0.flags.isEmpty } }
            .map { "\($0.title)\($0.enabled ? "" : " (off)")" }
    }
    /// How many of the keys that act now are on `input`.
    func offered(_ input: String) -> Int { keys.filter { $0.input == input }.count }
    #endif

    var typing: Bool { MacKeyFocus.commitEditing != nil || MacKeyFocus.editingField != nil || MacLibraryBrowser.shared.typing }

    func canPerform(_ spec: MacKeySpec, in window: NSWindow? = nil) -> Bool {
        guard let entry = entry(for: spec, in: answering(window ?? keyWindow)) else { return false }
        // Return is a new line in a text view of more than one.
        if typing, [MacKeySpec.returnKey, MacKeySpec.enter].contains(spec.input),
           let text = MacKeyFocus.editingField as? NSText, !text.isFieldEditor { return false }
        return !typing || entry.allowsDuringTextEditing
    }
    /// An Edit-menu action (`MacKeySpec.standard`) — its key or its menu item — as the registration on
    /// that key: what the Edit menu (`MacEditCommands`) asks for copy:, paste: and
    /// selectAll:. False while a field has the keys, which keeps its own.
    func canPerformStandard(_ action: Selector) -> Bool { MacKeySpec.standard(for: action).map { canPerform($0) } ?? false }
    func performStandard(_ action: Selector) {
        guard let spec = MacKeySpec.standard(for: action) else { return }
        perform(spec)
    }
    func perform(_ spec: MacKeySpec, in window: NSWindow? = nil) {
        guard canPerform(spec, in: window), let entry = entry(for: spec, in: answering(window ?? keyWindow)) else { return }
        #if DEBUG
        NSLog("[shortcut] %@ · input %@ · modifiers %lu", entry.title, spec.input, spec.flags.rawValue)
        #endif
        run(entry)
    }
    private func run(_ entry: Entry) {
        if entry.allowsDuringTextEditing {
            MacKeyFocus.endEditing()
            DispatchQueue.main.async { entry.action() }
        } else { entry.action() }
    }

    /// The keys that act now, each once.
    var keys: [MacKeySpec] {
        let window = answering(keyWindow), editing = typing
        var seen: Set<MacKeySpec> = []
        return order.reversed().compactMap { entries[$0] }
            .filter { $0.enabled && (!editing || $0.allowsDuringTextEditing) && inFront($0, of: window) }
            .flatMap(\.specs).filter { seen.insert($0).inserted }
    }

    // MARK: the menu

    struct MenuKey {
        var owner: UUID
        var title: String
        var key: MacKeySpec
        var enabled: Bool
    }
    /// The canonical key of each registration of the page in front, by title; aliases work and are not listed.
    /// Edit already lists Select All, Copy and Paste: a registration shows its first key Edit does not own (Paste
    /// Settings: ⇧⌘V), or none (Select All, Copy Settings' ⌘C).
    var menuKeys: [MenuKey] {
        let window = answering(keyWindow), editing = typing
        var seen: Set<MacKeySpec> = []
        return order.reversed().compactMap { id -> MenuKey? in
            guard let entry = entries[id], inFront(entry, of: window),
                  let key = entry.specs.first(where: { MacKeySpec.standard[$0] == nil }), seen.insert(key).inserted else { return nil }
            return MenuKey(owner: id, title: entry.title, key: key, enabled: entry.enabled && (!editing || entry.allowsDuringTextEditing))
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
    /// A menu item chosen.
    func perform(owner: UUID) {
        guard let entry = entries[owner], entry.enabled, !typing || entry.allowsDuringTextEditing else { return }
        run(entry)
    }
}

/// The app's key-downs, heard before anything else has them.
@MainActor
enum MacKeyMonitor {
    private static var monitor: Any?

    static func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { take(event) } ? nil : event
        }
    }

    /// Whether a registration, or a field's Esc, took the key.
    private static func take(_ event: NSEvent) -> Bool {
        let registry = MacShortcutRegistry.shared
        let window = event.window ?? NSApplication.shared.keyWindow
        // An input method has the keys while it composes: Return and Esc are its own.
        if let input = window?.firstResponder as? NSTextInputClient, input.hasMarkedText() { return false }
        let readings = MacKeySpec.readings(of: event)
        if let first = readings.first, MacKeySpec.standard[first] != nil { return false }
        if let spec = readings.first(where: { registry.canPerform($0, in: window) }) {
            registry.perform(spec, in: window)
            return true
        }
        // Esc ends a field's editing wherever the field is (the owner, 2026-10-26): the key a Mac's fields let go on.
        // A panel's (a save panel, an alert) is its Cancel.
        if !(window is NSPanel), readings.first == MacKeySpec(input: MacKeySpec.escape), MacKeyFocus.editingField != nil {
            MacKeyFocus.cancelEditing()
            return true
        }
        return false
    }
}

/// The "Keyboard Shortcuts" menu of the menu bar, made as it opens from the page in front.
///
/// `menuHasKeyEquivalent` says no to every key: the items show their keys and only the monitor acts on them, so no key
/// fires twice, and a plain key is never taken from a field by the menu (issue #112).
@MainActor
final class MacShortcutMenu: NSObject, NSMenuDelegate {
    static let shared = MacShortcutMenu()
    private lazy var item: NSMenuItem = {
        let menu = NSMenu(title: L("Keyboard Shortcuts"))
        menu.autoenablesItems = false
        menu.delegate = self
        let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }()
    private var watching: [NSObjectProtocol] = []

    /// Puts the menu before Window, and back there whenever SwiftUI makes the menu bar again.
    func start() {
        guard watching.isEmpty else { return }
        for name in [NSMenu.didAddItemNotification, NSMenu.didRemoveItemNotification, NSApplication.didBecomeActiveNotification] {
            watching.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { note in
                let menu = note.object as? NSMenu
                MainActor.assumeIsolated {
                    guard menu == nil || menu === NSApplication.shared.mainMenu else { return }
                    DispatchQueue.main.async { MacShortcutMenu.shared.install() }
                }
            })
        }
        install()
    }

    private func install() {
        guard let main = NSApplication.shared.mainMenu, main.items.count > 2 else { return }
        let title = L("Keyboard Shortcuts")
        if item.title != title { item.title = title; item.submenu?.title = title }
        guard item.menu !== main else { return }
        item.menu?.removeItem(item)
        let window = main.items.firstIndex { $0.submenu != nil && $0.submenu === NSApplication.shared.windowsMenu }
        main.insertItem(item, at: window ?? main.items.count - 1)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for key in MacShortcutRegistry.shared.menuKeys {
            let row = NSMenuItem(title: key.title, action: #selector(chosen(_:)), keyEquivalent: key.key.input)
            row.keyEquivalentModifierMask = key.key.flags
            row.target = self
            row.representedObject = key.owner
            row.isEnabled = key.enabled
            menu.addItem(row)
        }
    }

    func menuHasKeyEquivalent(_ menu: NSMenu, for event: NSEvent, target: AutoreleasingUnsafeMutablePointer<AnyObject?>,
                              action: UnsafeMutablePointer<Selector?>) -> Bool { false }

    @objc private func chosen(_ sender: NSMenuItem) {
        guard let owner = sender.representedObject as? UUID else { return }
        MacShortcutRegistry.shared.perform(owner: owner)
    }
}

/// A mounted view owns one registration for all of its aliases, and updates actions with the page's state.
struct MacKeyRegistration: NSViewRepresentable {
    var specs: [MacKeySpec]
    var title: String
    var enabled: Bool
    var action: () -> Void
    var allowsDuringTextEditing = false

    final class Token: NSView {
        let owner = UUID()
        private var entry: MacShortcutRegistry.Entry?
        func update(_ entry: MacShortcutRegistry.Entry) {
            self.entry = entry
            register()
        }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { register() } else { MacShortcutRegistry.shared.unregister(owner) }
        }
        private func register() {
            guard let window, var entry else { return }
            entry.window = window
            MacShortcutRegistry.shared.register(owner, entry: entry)
        }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
    func makeNSView(context: Context) -> Token { Token(frame: .zero) }
    func updateNSView(_ view: Token, context: Context) {
        view.update(.init(specs: specs, title: title, enabled: enabled, action: action,
                          allowsDuringTextEditing: allowsDuringTextEditing, coverLevel: context.environment.coverLevel))
    }
    static func dismantleNSView(_ view: Token, coordinator: ()) { MacShortcutRegistry.shared.unregister(view.owner) }
}
