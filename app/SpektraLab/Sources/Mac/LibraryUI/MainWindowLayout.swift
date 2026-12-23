//  MainWindowLayout.swift — the Mac's one window, and the mode as state (the owner, 2026-10-27).
//
//  "I don't want another page transition to happen when switching between library and develop/edit."
//  Until now 冲洗/编辑 was a page pushed over the library (`Route.develop` on the NavigationStack), each
//  page drawing its own bar and its own browser, so a mode press slid one window over another and made
//  the bar and the browser again (the browser's scroll position with them).
//
//  Now the window is this shell, mounted once: the bar (`WindowToolbar`) across the top, the browser panel
//  (`FloatingBrowser` round one `MacLibraryGrid`) at the right, and between them the mode's own content
//  — the library page's column and viewer, or the develop page's column, canvas and info strip. The mode
//  is the router's path, read, not pushed: a `.develop` on it is 冲洗/编辑, none is 图库. So everything that
//  already asks the path — ⌘[ (`router.back`), `toLibrary`, a
//  develop page's own ways back — means the same as before, and only what the window draws changed.
//
//  - The full-window pages — the Light Table, the photo and gallery pages — are only what lies *above* the last
//    develop (`MacShellPath`); `RootView` draws them over the shell, which stays mounted.
//  - The library page stays mounted while 冲洗/编辑 is in front (hidden, its keys off), so its sidebar's
//    scroll, its presentations and its state are as they were when 图库 comes back. The develop page is
//    made on entering and let go on leaving, as before (its session keeps and leaves as it did).
//  - The bar and the panel are drawn at the Mac-point scale in every mode (`interfaceScaled(.macPoints)`);
//    until now the develop page drew its copies at the window-point scale, ~12 % larger.
//  - The develop page tells the bar what its half holds — undo, the actions, its crop, its column — as a
//    plain value with closures (`MacDevelopBar` in `MacShellBar`), not as views: a page's views cannot be
//    drawn outside it.
//
//  Mac only. The window and the reference device keep their pages and their pushes.

import AppKit
import SwiftUI

/// What the develop page in front gives the window's bar: its state, as values, and its acts, as closures.
struct MacDevelopBar {
    /// Which page this is (its session), so a page leaving clears only its own.
    let owner: ObjectIdentifier
    var frameID: LibraryFrame.ID
    var surface: WorkspaceMode
    /// An inline crop is open: the mode row and the actions stand down (its Cancel and Done are the way on).
    var inCrop: Bool
    var columnShown: Bool
    var toggleColumn: () -> Void
    var crop: () -> Void
    var cropEnabled: Bool
    var chooseSurface: (WorkspaceMode) -> Void
    var canUndo: Bool, canRedo: Bool
    var undo: () -> Void, redo: () -> Void
    var resetTitle: String?, resetEnabled: Bool
    var reset: () -> Void
    var copySettings: () -> Void, presets: () -> Void, settings: () -> Void
    var pasteEnabled: Bool, pasteHint: String
    var paste: () -> Void
    var compareOn: Bool, compareEnabled: Bool, originalOn: Bool
    var compare: () -> Void, toggleOriginal: () -> Void
    /// Space, down, repeated or up: the original (`DevelopWorkspace.spaceOriginal`). True where the page took it.
    var space: (KeyPress.Phases) -> Bool
    var export: () -> Void
    /// Another frame on this page (`switchFrame`): what a browser row asks for in 冲洗/编辑.
    var open: (LibraryFrame.ID) -> Void
}

/// The bar's share the develop page publishes (`DevelopWorkspace.publishShellBar`); nil in 图库.
@MainActor @Observable
final class MacShellBar {
    static let shared = MacShellBar()
    var develop: MacDevelopBar?
}

/// The router's path as the window draws it: up to and including the last develop is the shell's (the
/// mode), what lies above it the full-window pages drawn over it (`RootView.stack`).
enum MacShellPath {
    static func isDevelop(_ r: Route) -> Bool { if case .develop = r { true } else { false } }

    static func split(_ path: [Route]) -> (base: [Route], stacked: [Route]) {
        guard let i = path.lastIndex(where: isDevelop) else { return ([], path) }
        return (Array(path[...i]), Array(path[(i + 1)...]))
    }

    /// The develop in the shell, if any.
    static func develop(_ path: [Route]) -> Route? { split(path).base.last }
}

/// The library's ways onward, shared by its page and the window's bar and browser.
@MainActor
enum MacLibraryGo {
    /// Opens `image` on the develop page (the store makes its frame the first time). Among several chosen
    /// it carries them all, in the grid's order; alone, itself.
    static func open(_ image: MacImage, model: AppServices) {
        let store = MacLibraryUI.store(model)
        let browser = MacLibraryBrowser.shared
        browser.lastOpened = image.id
        let chosen = browser.selection
        let ids = chosen.count > 1 && chosen.contains(image.id) ? store.images.filter { chosen.contains($0.id) }.map(\.id) : [image.id]
        Task {
            do { try await store.openInDevelop(ids, focus: image.id) } catch { MacLibraryActions.shared.refusal = error.localizedDescription }
        }
    }

    /// A mode pressed in 图库: 冲洗 or 编辑 opens a picture on that surface — a chosen one, or else the
    /// picture `modePicture` resolves (the owner, 2026-10-27: a selection is not required), which also
    /// becomes the selection the browser shows.
    static func choose(_ mode: WorkspaceMode, rows: [MacImage], model: AppServices) {
        guard mode != .library, let image = modePicture(rows) else { return }
        let browser = MacLibraryBrowser.shared
        browser.selection = [image.id]
        browser.focus = image.id
        MacDevelopWanted.surface = mode == .edit ? .edit : .develop
        open(image, model: model)
    }

    /// The browser's focus, else the picture this library last opened, else the first row in the current
    /// sort. Nil only when the browser has no rows — the one case the modes stand down.
    static func modePicture(_ rows: [MacImage]) -> MacImage? {
        let browser = MacLibraryBrowser.shared
        if let id = browser.focus, let image = rows.first(where: { $0.id == id }) { return image }
        if let id = browser.lastOpened, let image = rows.first(where: { $0.id == id }) { return image }
        return rows.first
    }

    /// 裁剪 while browsing (the owner, 2026-10-26): the picture's pre-film crop, made a frame first if the
    /// library has never opened it. Over the library the crop page is a cover.
    static func crop(_ image: MacImage, model: AppServices) {
        let store = MacLibraryUI.store(model)
        if let id = image.develop?.frameID { model.router.show(.crop(id)); return }
        guard let macStore = store as? CatalogSourcesStore else { return }
        Task {
            guard let made = try? await macStore.frames(for: [image.id]), let id = made.frames[image.id] else { return }
            model.router.show(.crop(id))
        }
    }

    /// The grid takes the window (the owner, 2026-10-26), in any mode: pressed in 冲洗/编辑 it goes to 图库
    /// with it on; pressed again, the viewer has the window back.
    static func fullGrid(model: AppServices) {
        let browser = MacLibraryBrowser.shared
        browser.fullGrid.toggle()
        guard browser.fullGrid else { return }
        browser.viewerShown = true
        model.router.toLibrary()
    }

    /// The Light Table with `images` laid on it; with none, as it is.
    static func putOnLightTable(_ images: [MacImage], model: AppServices) {
        let store = MacLibraryUI.store(model)
        Task {
            do { try await store.putOnLightTable(images.map(\.id)) } catch { MacLibraryActions.shared.refusal = error.localizedDescription }
        }
    }
}

struct MainWindowLayout: View {
    @Environment(AppServices.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(FrameCatalog.self) private var library
    @AppStorage(InterfaceScale.key) private var scaleChoice = InterfaceScale.standard.rawValue
    /// A drag the import page takes is over the window (`MacImportDropZone`, `MacDropOffer`).
    @State private var dropWatch = MacImportDropWatch()

    @Environment(\.coverLevel) private var coverLevel

    private var browser: MacLibraryBrowser { MacLibraryBrowser.shared }
    private var bar: MacShellBar { MacShellBar.shared }
    private var actions: MacLibraryActions { MacLibraryActions.shared }

    var body: some View {
        let store = MacLibraryUI.store(model)
        let rows = store.images
        let develop = MacShellPath.develop(router.path)
        let f = (InterfaceScale(rawValue: scaleChoice) ?? .standard).factor(.macPoints)
        // In four parts, each a call: as one chain it is more than Xcode 26.3's compiler takes.
        followed(asking(keyed(page(store, rows, develop, factor: f), store, rows), store), store, rows, inDevelop: develop != nil)
    }

    /// The bar over the mode's content and the browser's panel.
    private func page(_ store: any MacLibraryData, _ rows: [MacImage], _ develop: Route?, factor f: CGFloat) -> some View {
        VStack(spacing: 0) {
            // The bar, the keys and the watches of the develop page's half read apart (`OwnReads`): the page republishes
            // its half for every Undo that greys (each press and lift), and read here each re-made the whole window —
            // its browser grid and the develop page under it (2.4.0 A2).
            OwnReads { topBar(store, rows, inDevelop: develop != nil) }
                .interfaceScaled(.macPoints)
                .frame(height: WindowToolbar<EmptyView, EmptyView, EmptyView>.height * f)
                .zIndex(1)      // the glass's shadow falls on the page under the bar
                #if DEBUG
                .onAppear { MacShellTrace.appeared("bar") }
                #endif
            GeometryReader { geo in
                HStack(spacing: 0) {
                    content(develop)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if browser.viewerShown {
                        panel(store, rows, inDevelop: develop != nil, room: geo.size, factor: f)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
    }

    /// `page` with what is dropped on it and the keys.
    private func keyed(_ page: some View, _ store: any MacLibraryData, _ rows: [MacImage]) -> some View {
        page
        // Pictures and folders dragged from Finder, in every mode: the import page with them as picked
        // (`MacImportDrop`, 2026-11-05). Refused (the cursor's ⊘) under another page's cover or sheet, and
        // for files that are not pictures, folders or catalogs; not answered at all for a drag from inside
        // the app or one with no file (`MacDropOffer`, 2026-11-09).
        .macImportDropZone(router: router, watch: dropWatch)
        .overlay {
            if dropWatch.shown || browser.dropReading != nil { MacImportDropNote(reading: browser.dropReading).ignoresSafeArea() }
        }
        // A key while the note is up: it belongs to no drag (a backstop; a drag's end is heard).
        .onKeyPress(phases: .down) { _ in
            if dropWatch.shown { dropWatch.apply { $0.interrupted() } }
            return .ignored
        }
        .background { OwnReads { shellKeys(store, rows) } }
        .background { OwnReads { ratingKeys(store, rows) } }
        .background { OwnReads { developWatch(store, rows) } }
        // A click anywhere outside the field being edited ends its editing (the owner, 2026-10-26: the
        // search and filter fields "never leave their editing state … it blocks the keyboard").
        .modifier(MacEndEditingOnClick())
        // Esc ends a field's editing wherever the field is: `MacKeyMonitor`.
    }

    /// `page` with the library's dialogs and the two pickers asked for over it.
    private func asking(_ page: some View, _ store: any MacLibraryData) -> some View {
        page
        .macLibraryDialogs()
        // A double exposure's second exposure, asked for over the library (合成 with one picture chosen).
        .spkSheet(item: Binding(get: { actions.secondExposure }, set: { actions.secondExposure = $0 }), detents: [.large]) { asking in
            MacPhotoPicker(title: L("Double Exposure"), subtitle: L("Choose the second exposure, on the same frame of film"),
                           marked: [asking.first], markedText: L("Same one, mirrored"), confirm: L("Create"),
                           close: { actions.secondExposure = nil }) { second in
                actions.makeDouble(from: asking.first, with: second, model: model)
            }
            .appEnvironment(model)
        }
        // A half-frame pair's second frame, asked for near the first (合成 › 半格组 with one picture chosen; DESIGN §4).
        .spkSheet(item: Binding(get: { actions.pairSecond }, set: { actions.pairSecond = $0 }), detents: [.large]) { asking in
            MacPairPicker(title: L("Choose the Second Frame"), confirm: L("Create"),
                          anchor: MacPairAnchor(image: asking.first.id, frame: asking.first.develop?.frameID, url: asking.first.url),
                          close: { actions.pairSecond = nil }) { second in
                Task { await actions.makePair(from: asking.first, with: second, store: store, model: model) }
            }
            .appEnvironment(model)
        }
    }

    /// `page` with what follows the library's choices, the search field and the mode.
    private func followed(_ page: some View, _ store: any MacLibraryData, _ rows: [MacImage], inDevelop: Bool) -> some View {
        page
        .task { await store.start() }
        .onChange(of: store.selectedCollectionID) { _, _ in browser.collectionChanged() }
        .onChange(of: store.selectedSourceID) { _, _ in browser.collectionChanged() }
        // The pair's row has landed (`MacPairRows.swift`): chosen, and scrolled to.
        .onChange(of: actions.landing.flatMap { id in rows.first { $0.develop?.frameID == id }?.id }) { _, row in
            guard let row else { return }
            actions.landing = nil
            choose(row)
        }
        // The search field reaches the query a moment after the typing stops — in every mode.
        .task(id: browser.search) {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, store.query.text != browser.search else { return }
            var q = store.query
            q.text = browser.search
            await store.apply(q)
        }
        // Back in 图库: the window's own key chain takes hold again — the develop page had it while it was
        // in front (`DevelopWorkspace` is `.focusable`), and a page that comes back has no one to ask for it.
        .onChange(of: inDevelop) { _, isDevelop in
            if !isDevelop { MacKeyFocus.shared.takeKeys() }
        }
        #if DEBUG
        .onChange(of: inDevelop) { _, on in MacShellTrace.mode(on ? "develop" : "library") }
        #endif
    }

    /// What follows the library's frames, the develop page's half of the bar and the browser's choice, in a view of its
    /// own (`OwnReads`): the rows' develop column, the open frame's row chosen, a row chosen opened.
    private func developWatch(_ store: any MacLibraryData, _ rows: [MacImage]) -> some View {
        Color.clear.frame(width: 0, height: 0)
            // A frame made, developed or changed: the rows' develop column again. The library's frames are read here and
            // not in the window's body: every step on the develop page writes its frame's edit (2.4.0 A2).
            .onChange(of: Self.signature(library.frames)) { _, _ in (store as? MacDevelopRefreshing)?.refreshDevelopInfo() }
            // 冲洗/编辑: the open frame's row is the chosen one — unless others are chosen beside it (the batch).
            .onChange(of: bar.develop?.frameID, initial: true) { _, _ in markOpen(rows) }
            .onChange(of: rows.count) { _, _ in markOpen(rows) }
            // 冲洗/编辑: a click that leaves one row chosen opens it, as Capture One's browser does (the owner,
            // 2026-10-26: the canvas must follow "when you click a new image"). A ⌘/⇧ batch leaves the open
            // picture where it is, and `markOpen` choosing the open row is no new picture.
            .onChange(of: browser.selection) { _, chosen in
                guard let dev = bar.develop, MacShellPath.develop(router.path) != nil, !dev.inCrop,
                      chosen.count == 1, let id = chosen.first,
                      let row = rows.first(where: { $0.id == id }),
                      row.develop?.frameID != dev.frameID else { return }
                openRow(row, store: store)
            }
            .accessibilityHidden(true)
    }

    /// The mode's content: the library page (mounted always, hidden under 冲洗/编辑), and the develop page
    /// over it while a develop is on the path. No transition: the swap is the frame it happens in.
    @ViewBuilder private func content(_ develop: Route?) -> some View {
        ZStack {
            LibraryScreen()
                .opacity(develop == nil ? 1 : 0)
                .allowsHitTesting(develop == nil)
                .accessibilityHidden(develop != nil)
                // Hidden, it hears no key and no wheel either (`WindowPlace.takes`, `MacShortcutRegistry`).
                .environment(\.coverLevel, develop == nil ? coverLevel : -1)
            if let develop {
                RouteContent(route: develop)
                    .id(develop)
            }
        }
        .transaction { $0.animation = nil }
    }

    /// Shell bindings are off under fields, presentations, stacked pages and inline crop.
    private var shortcutsFree: Bool { Self.shortcutsFree(router) }

    private static func shortcutsFree(_ router: AppRouter) -> Bool {
        let browser = MacLibraryBrowser.shared, actions = MacLibraryActions.shared
        return !browser.typing && !browser.modal && router.cover == nil && router.sheets.isEmpty
            && MacShellPath.split(router.path).stacked.isEmpty && MacShellBar.shared.develop?.inCrop != true
            && !actions.confirmingRemoval && actions.refusal == nil && !MacVariantActions.shared.confirmingDelete
    }

    @ViewBuilder private func shellKeys(_ store: any MacLibraryData, _ rows: [MacImage]) -> some View {
        let free = shortcutsFree
        let dev = MacShellPath.develop(router.path) != nil ? bar.develop : nil
        MacShortcutButton(.grid, enabled: free) { MacLibraryGo.fullGrid(model: model) }
        MacShortcutButton(.browser, enabled: free) { browser.viewerShown.toggle() }
        MacShortcutButton(.column, enabled: free) {
            if let dev { dev.toggleColumn() } else { browser.sidebarShown.toggle() }
        }
        MacShortcutButton(.crop, enabled: free && (dev?.cropEnabled ?? (browser.primary(rows) != nil))) {
            if let dev { dev.crop() } else if let row = browser.primary(rows) { MacLibraryGo.crop(row, model: model) }
        }
        MacShortcutButton(.lightTable, enabled: free) {
            MacLibraryGo.putOnLightTable(rows.filter { browser.selection.contains($0.id) }, model: model)
        }
        MacShortcutButton(.selectAll, enabled: free && !rows.isEmpty) { browser.selectAll(rows) }
        MacShortcutButton(.selectNone, enabled: free && !browser.selection.isEmpty) { browser.selectNone() }
        MacShortcutButton(.invert, enabled: free && !rows.isEmpty) {
            browser.selection = Set(rows.map(\.id)).subtracting(browser.selection)
        }
        MacShortcutButton(.previous, enabled: free && !rows.isEmpty) { browser.move(-1, extend: false, in: rows) }
        MacShortcutButton(.next, enabled: free && !rows.isEmpty) { browser.move(1, extend: false, in: rows) }
        MacShortcutButton(.first, enabled: free && !rows.isEmpty) { if let row = rows.first { choose(row.id) } }
        MacShortcutButton(.last, enabled: free && !rows.isEmpty) { if let row = rows.last { choose(row.id) } }
        MacShortcutButton(.compare, enabled: free && dev?.compareEnabled == true) { dev?.compare() }
        // Space: the original, held or switched (Settings › General › Keyboard; `MacSpaceKey`).
        MacShortcutButton(.original, enabled: free && dev != nil) { if let dev { MacSpaceKey.pressed(dev) } }
        // ⌘C copies the open frame's settings (冲洗/编辑) or the chosen picture's (图库) with the groups last
        // ticked; ⇧⌘C asks on the sheet. ⌘V (⇧⌘V) pastes onto every chosen picture, or onto the open frame
        // when it is the only one or nothing is chosen (`pasteSettings`). Both arrive as Edit's Copy and
        // Paste, so a field being edited keeps its own (`MacKeySpec.standard`).
        let source = dev?.frameID ?? browser.primary(rows)?.develop.map(\.frameID).flatMap { library.frame($0)?.id }
        MacShortcutButton(.copy, enabled: free && source != nil) {
            if let source { actions.copySettings(of: source, model: model) }
        }
        MacShortcutButton(.copyChoosing, enabled: free && source != nil) {
            if let dev { dev.copySettings() } else if let source { router.present(.copySettings(source)) }
        }
        MacShortcutButton(.paste, enabled: free && library.clipboard != nil && (dev != nil || !browser.selection.isEmpty)) {
            pasteSettings(store, rows, dev)
        }
        MacShortcutButton(.previousSettings, enabled: free && dev != nil && actions.previousFrame(model) != nil) {
            if !MacAppKitEdit.isKeyRepeat { actions.applyPrevious(rows: rows, model: model) }
        }
        MacShortcutButton(.reset, enabled: free && dev?.resetEnabled == true) { dev?.reset() }
        MacShortcutButton(.export, enabled: free && (dev != nil || !browser.selection.isEmpty)) {
            if let dev { dev.export() } else { browser.exportAsked = true }
        }
        MacShortcutButton(.exportAgain, enabled: free && (dev != nil || !browser.selection.isEmpty)) {
            if MacAppKitEdit.isKeyRepeat { return }
            if let dev {
                actions.exportAgain({ MacExportPage.pictures(MacDevelopExport.ids(current: dev.frameID, model: model), in: library) }, model: model, page: dev.export)
            } else {
                let chosen = rows.filter { browser.selection.contains($0.id) }
                actions.exportAgain({ try await MacExportPage.resolve(chosen, in: store) }, model: model) { browser.exportAsked = true }
            }
        }
        ForEach([MacShortcut.red, .yellow, .green], id: \.rawValue) { shortcut in
            MacShortcutButton(shortcut, enabled: free && !browser.selection.isEmpty && store.selectedSource?.isHelperBacked == true) {
                let label: MacColorLabel = shortcut == .red ? .red : shortcut == .yellow ? .yellow : .green
                let ids = rows.filter { browser.selection.contains($0.id) }.map(\.id)
                Task {
                    do { try await store.setColorLabel(label, for: ids) }
                    catch { actions.refusal = error.localizedDescription }
                }
            }
        }
        // F2 New Variant, F3 Clone Variant (Capture One's keys on the Mac; PRD-G §3): the Image menu's acts, on the open
        // frame in 冲洗/编辑, else on the chosen pictures (`MacVariantActions.menuCells`). Refused, the key does nothing
        // and the Image menu says why.
        let cells = MacVariantActions.menuCells(model)
        let variantsFree = free && MacVariantActions.refusal(.new, cells, model: model) == nil
        MacShortcutButton(.newVariant, enabled: variantsFree) {
            if MacAppKitEdit.isKeyRepeat { return }
            MacVariantActions.shared.perform(.new, MacVariantActions.menuCells(model), model: model)
        }
        MacShortcutButton(.cloneVariant, enabled: variantsFree) {
            if MacAppKitEdit.isKeyRepeat { return }
            MacVariantActions.shared.perform(.clone, MacVariantActions.menuCells(model), model: model)
        }
        MacShortcutButton(.fullScreen, enabled: free) {
            MacPointer.mainWindow?.toggleFullScreen(nil)
        }
    }

    /// ⌘V: the chosen pictures, all of them; in 冲洗/编辑 with nothing chosen but the open frame, the page's
    /// own Paste (its session, its Undo, its alert for a film this build does not have).
    private func pasteSettings(_ store: any MacLibraryData, _ rows: [MacImage], _ dev: MacDevelopBar?) {
        // ⌘V held down is one paste: AppKit fires a menu's key on every repeat (the review, 2026-11-05).
        if MacAppKitEdit.isKeyRepeat { return }
        let chosen = rows.filter { browser.selection.contains($0.id) }
        if let dev, chosen.allSatisfy({ $0.develop?.frameID == dev.frameID }) { dev.paste(); return }
        actions.pasteSettings(onto: chosen, store: store, model: model)
    }

    /// 0–5 on the chosen pictures, in every mode (the owner, 2026-10-27: the stars could not be changed in
    /// 冲洗 and 编辑 — the digits lived on the library page, which keeps no keys while hidden). Off while a
    /// field has the keyboard or a full-window page is over the shell.
    @ViewBuilder private func ratingKeys(_ store: any MacLibraryData, _ rows: [MacImage]) -> some View {
        let free = shortcutsFree
        ForEach(0...5, id: \.self) { r in
            HiddenKeyEquivalent(title: MacWords.rating(r), key: KeyEquivalent(Character(String(r))), enabled: free) {
                let ids = rows.filter { browser.selection.contains($0.id) }.map(\.id)
                guard !ids.isEmpty, store.selectedSource?.isHelperBacked == true else { return }
                if model.settings.advanceAfterRating && MacAppKitEdit.isKeyRepeat { return }
                actions.rate(r, ids: ids, model: model)
            }
        }
    }

    // MARK: the bar

    private func topBar(_ store: any MacLibraryData, _ rows: [MacImage], inDevelop: Bool) -> some View {
        let dev = inDevelop ? bar.develop : nil
        return WindowToolbar(browser: browser) {
            sharedControls(store, rows, dev)
        } mode: {
            modeSwitch(rows, dev, inDevelop: inDevelop)
        } actions: {
            if let dev, !dev.inCrop { MacDevelopActions(bar: dev) }
            // 图库 only: 合成, of the pictures chosen (the owner's decision 10).
            else if !inDevelop {
                MacCombineMenu(chosen: browser.picked(in: rows),
                               makeDouble: { images in actions.makeDouble(images, store: store, model: model) },
                               makePair: { images in actions.makePair(images, store: store, model: model) })
            }
        }
    }

    @ViewBuilder private func sharedControls(_ store: any MacLibraryData, _ rows: [MacImage], _ dev: MacDevelopBar?) -> some View {
        if let dev {
            MacSharedControls(store: store, browser: browser, columnShown: dev.columnShown,
                              toggleColumn: dev.toggleColumn,
                              lightTable: { MacLibraryGo.putOnLightTable($0, model: model) },
                              fullGrid: { MacLibraryGo.fullGrid(model: model) },
                              crop: dev.crop, cropping: dev.inCrop, cropEnabled: dev.cropEnabled)
        } else {
            let picture = browser.primary(rows)
            MacSharedControls(store: store, browser: browser, columnShown: browser.sidebarShown,
                              toggleColumn: { browser.sidebarShown.toggle() },
                              lightTable: { MacLibraryGo.putOnLightTable($0, model: model) },
                              fullGrid: { MacLibraryGo.fullGrid(model: model) },
                              // Always there, disabled with nothing chosen: the bar must not change shape
                              // when a picture is picked (the owner, 2026-10-27).
                              crop: { if let picture { MacLibraryGo.crop(picture, model: model) } },
                              cropEnabled: picture != nil)
        }
    }

    @ViewBuilder private func modeSwitch(_ rows: [MacImage], _ dev: MacDevelopBar?, inDevelop: Bool) -> some View {
        if inDevelop {
            MacModeSwitch(current: dev?.surface ?? .develop, standsDown: dev?.inCrop ?? false) { mode in
                switch mode {
                case .library: router.toLibrary()
                case .develop, .edit:
                    browser.fullGrid = false      // a surface wants the picture: the viewer comes back
                    dev?.chooseSurface(mode)
                }
            }
        } else {
            // 冲洗 and 编辑 need no selection (the owner, 2026-10-27); only a library with no rows stands
            // them down, saying why in place.
            MacModeSwitch(current: .library,
                          enabled: { mode in mode == .library || !rows.isEmpty },
                          unavailable: { mode in (mode == .library || !rows.isEmpty) ? nil : L("There is no picture to open") },
                          choose: { mode in
                              browser.fullGrid = false
                              MacLibraryGo.choose(mode, rows: rows, model: model)
                          })
        }
    }

    // MARK: the browser

    /// The floating panel, drawn at the Mac-point scale whatever the mode: its width is the page's
    /// figure × the scale, no wider than the window leaves beside the column and the least picture.
    private func panel(_ store: any MacLibraryData, _ rows: [MacImage], inDevelop: Bool, room: CGSize, factor f: CGFloat) -> some View {
        let column: CGFloat
        if inDevelop {
            // The develop column is scene points on a page drawn at the window-point factor.
            let padF = (InterfaceScale(rawValue: scaleChoice) ?? .standard).factor(.padPoints)
            let shown = bar.develop?.columnShown ?? true
            column = shown ? PaneDividers.shared.column(in: room.width / padF) * padF / f : 0
        } else {
            column = browser.sidebarShown ? MacMetric.pt(browser.sidebarWidth) : 0
        }
        let limit = FloatingBrowser<EmptyView>.limit(width: room.width / f, column: column)
        // The whole room right of the column when the grid has the window; its kept width otherwise.
        let width = (browser.fullGrid ? room.width / f - column : min(MacMetric.pt(browser.browserWidth), limit)) + 6
        return FloatingBrowser(browser: browser, limit: limit, full: browser.fullGrid) {
            MacLibraryGrid(store: store, browser: browser, rows: rows,
                           open: { row in openRow(row, store: store) },
                           lightTable: { MacLibraryGo.putOnLightTable($0, model: model) },
                           makePair: { images in actions.makePair(images, store: store, model: model) },
                           makeDouble: { images in actions.makeDouble(images, store: store, model: model) },
                           confirmRemoval: { ids in actions.ask(ids) },
                           // The thumbnails' size in 冲洗/编辑 too (the owner, 2026-10-26: the cells are
                           // squares sized by this slider, so the canvas's browser needs it as the
                           // library's does). The header drops it whole when its width cannot hold it.
                           bar: .slim, sizeSlider: true, viewer: false)
        }
        .padding(.top, 6)
        .interfaceScaled(.macPoints)
        .frame(width: width * f)
        #if DEBUG
        .onAppear { MacShellTrace.appeared("browser") }
        #endif
    }

    /// A row opened (a double click, Return in the grid): in 图库 into Develop; in 冲洗/编辑 onto the page,
    /// made a frame first if the library has never opened it.
    private func openRow(_ row: MacImage, store: any MacLibraryData) {
        browser.fullGrid = false
        if let dev = bar.develop, MacShellPath.develop(router.path) != nil {
            MacDevelopOpening.open(row, store: store) { dev.open($0) }
        } else {
            MacLibraryGo.open(row, model: model)
        }
    }

    private func choose(_ row: MacImage.ID) {
        browser.selection = [row]
        browser.focus = row
        browser.scrollTarget = row
    }

    /// The open frame's row is the chosen one, unless the person has chosen others beside it.
    private func markOpen(_ rows: [MacImage]) {
        guard let current = bar.develop?.frameID, MacShellPath.develop(router.path) != nil,
              let row = rows.first(where: { $0.develop?.frameID == current })?.id,
              !browser.selection.contains(row) else { return }
        choose(row)
    }

    /// What of the frames the develop column depends on: which frames, their film, their develop's state.
    private static func signature(_ frames: [LibraryFrame]) -> Int {
        var h = Hasher()
        h.combine(frames.count)
        for f in frames {
            h.combine(f.id)
            h.combine(f.edit.params.filmStock)
            h.combine(f.develop.isBusy)
            h.combine(f.developed?.stamp)
            h.combine(f.isFavourite)
        }
        return h.finalize()
    }
}

/// Undo, Redo, the actions menu (Reset, Copy Settings, Presets, Canvas Colour Space, Settings), Paste, Compare,
/// then Export: the develop page's half of the bar, drawn from its `MacDevelopBar`.
struct MacDevelopActions: View {
    let bar: MacDevelopBar
    @Environment(AppSettings.self) private var settings
    @Environment(AppServices.self) private var model

    private var disc: CGFloat { MacMetric.pt(28) }

    var body: some View {
        HStack(spacing: MacMetric.pt(6)) {
            ControlCluster(spacing: MacMetric.pt(6)) {
                Button(action: bar.undo) { round("arrow.uturn.backward") }
                    .disabled(!bar.canUndo).accessibilityLabel(L("Undo"))
                Button(action: bar.redo) { round("arrow.uturn.forward") }
                    .disabled(!bar.canRedo).accessibilityLabel(L("Redo"))
            }
            ControlCluster(spacing: MacMetric.pt(6)) {
                // ⌘Z and ⇧⌘Z are the Edit menu's (`DevelopMenuCommands`), which knows a field being edited.
                Menu {
                    Button(L("Undo"), action: bar.undo).disabled(!bar.canUndo)
                    Button(L("Redo"), action: bar.redo).disabled(!bar.canRedo)
                    Button(L("Reset") + (bar.resetTitle.map { " " + $0 } ?? ""), action: bar.reset)
                        .disabled(!bar.resetEnabled)
                    Divider()
                    Button(L("Copy Settings"), action: bar.copySettings)
                    // Whose settings they are is in the item: the last picture may be one only passed by.
                    let last = MacLibraryActions.shared.previousFrame(model)
                    Button(last.map { L("Apply Settings of \($0.fileName)") } ?? L("Apply Previous Settings")) {
                        MacLibraryActions.shared.applyPrevious(rows: MacLibraryUI.store(model).images, model: model)
                    }
                    .disabled(last == nil)
                    .accessibilityIdentifier("mac.develop.apply-previous")
                    Button(L("Edit Combinations"), action: bar.presets)
                    Divider()
                    // The space the canvas shows its picture in (`CanvasGamut`, 2.2.1): a proof, never an edit. This is
                    // the Mac's menu; the host's `DevelopWorkspace.moreMenu` has the same picker.
                    Picker(L("Canvas Colour Space"), selection: Binding(get: { settings.canvasGamut },
                                                                       set: { settings.canvasGamut = $0 })) {
                        ForEach(CanvasGamut.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("mac.develop.canvas-gamut")
                    Divider()
                    Button(L("Settings"), action: bar.settings)
                } label: { round("ellipsis") }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                    .accessibilityLabel(L("Edit actions"))
                    .accessibilityIdentifier("v5.edit-actions")
                Button(action: bar.paste) { round("doc.on.clipboard") }
                    .disabled(!bar.pasteEnabled)
                    .accessibilityLabel(L("Paste Settings"))
                    .accessibilityHint(bar.pasteHint)
                    .accessibilityIdentifier("v5.paste")
                Button(action: bar.compare) { round("rectangle.lefthalf.filled", selected: bar.compareOn) }
                    .disabled(!bar.compareEnabled)
                    .accessibilityLabel(L("Compare"))
                    .accessibilityAddTraits(bar.compareOn ? .isSelected : [])
                    .contextMenu {
                        Button(bar.originalOn ? L("Process") : L("Original", as: "the picture"), action: bar.toggleOriginal)
                    }
            }
            CapsuleButton(title: L("Export"), height: disc, width: MacMetric.pt(84), action: bar.export)
                .padding(.leading, MacMetric.pt(2))
        }
        .buttonStyle(.plain)
        .fixedSize()
    }

    private func round(_ name: String, selected: Bool = false) -> some View {
        Image(systemName: name).font(.system(size: disc * 0.42))
            .foregroundStyle(selected ? Theme.onSelection : Theme.text)
            .frame(width: disc, height: disc)
            .controlGround(Circle(), lit: selected ? Theme.accent : nil)
            .contentShape(Circle())
    }
}

/// Who has the keys: a field being edited, or the page (`MacLibraryPage`, `DevelopWorkspace`).
///
/// A Mac's field keeps the keys until something asks it to stand down, and nothing on these pages did: the owner,
/// 2026-10-26 — "the two search fields never quit their input status … it blocks the keyboard so only some keyboard
/// functions work". A field that keeps the keys takes every letter and arrow, so the browser's own shortcuts never see
/// them. The pages' keys need no first responder of their own: `MacKeyMonitor` hears them whatever is first.
///
/// `pulse` counts the times a field has been left: each field clears its own focus on it, and a page in front takes the
/// focus again (`MacEndEditingOnClick`).
@MainActor @Observable
final class MacKeyFocus {
    static let shared = MacKeyFocus()
    private(set) var pulse = 0
    struct Commit {
        let owner: UUID
        let finish: () -> Void
        /// Esc: what is typed goes, and the field closes (a slider's number, 2026-11-11). Nil: Esc is `finish`.
        var cancel: (() -> Void)? = nil
    }
    /// Numeric fields commit synchronously before a page's Return action reads their bound values.
    static var commitEditing: Commit?

    /// The field being edited, if any: the key window's first responder when it takes text. A `TextField`'s is the
    /// window's field editor, a `TextEditor`'s its own text view; selectable text that cannot be typed in is none.
    static var editingField: NSView? {
        guard let text = NSResponder.spkFirstResponder as? NSText, text.isEditable else { return nil }
        return text
    }

    /// A page in front asks for the keys again (a click that is not on a field).
    ///
    /// Each field clears its own focus on the pulse; one that did not is let go of a turn after.
    func takeKeys() {
        pulse += 1
        MacLibraryBrowser.shared.typing = false
        guard let field = Self.editingField, let window = field.window else { return }
        DispatchQueue.main.async { if window.firstResponder === field { window.makeFirstResponder(nil) } }
    }

    /// Esc: a field that can put its text back does (a slider's number); any other ends as `endEditing`.
    static func cancelEditing() {
        guard let cancel = commitEditing?.cancel else { endEditing(); return }
        cancel()
        shared.takeKeys()
    }

    /// Editing ends — the field keeps its text, it only stops taking the keys.
    static func endEditing() {
        guard editingField != nil || commitEditing != nil else { return }
        commitEditing?.finish()
        shared.takeKeys()
    }
}

extension NSResponder {
    /// What has the keys: the key window's first responder (the app's main window's while no window is key).
    @MainActor static var spkFirstResponder: NSResponder? {
        (NSApplication.shared.keyWindow ?? MacPointer.mainWindow)?.firstResponder
    }
}

/// A click that lands anywhere but on the field being edited ends its editing — a Mac's fields do, and
/// Finder's search does. The press itself still goes to what it hit: it is only listened to.
struct MacEndEditingOnClick: ViewModifier {
    @State private var watch = Watch()

    func body(content: Content) -> some View {
        content
            .onAppear { watch.start() }
            .onDisappear { watch.stop() }
    }

    @MainActor private final class Watch {
        private var monitor: Any?
        private var opening: NSObjectProtocol?

        func start() {
            guard monitor == nil else { return }
            letGoOfTheFirstField()
            monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
                MainActor.assumeIsolated { Self.pressed(event) }
                return event
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            if let opening { NotificationCenter.default.removeObserver(opening) }
            opening = nil
        }

        /// AppKit gives a window's keys to its first field as the window opens: here the library's search, which would
        /// take the pages' single-key shortcuts as words. Only the first time the main window has the keys.
        private func letGoOfTheFirstField() {
            if let window = MacPointer.mainWindow, window.isKeyWindow { Self.letGo(window); return }
            opening = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil,
                                                             queue: .main) { [weak self] note in
                let window = note.object as? NSWindow
                MainActor.assumeIsolated {
                    guard let self, let window, window === MacPointer.mainWindow else { return }
                    if let opening = self.opening { NotificationCenter.default.removeObserver(opening) }
                    self.opening = nil
                    Self.letGo(window)
                }
            }
        }

        private static func letGo(_ window: NSWindow) {
            DispatchQueue.main.async { if window.firstResponder is NSText { window.makeFirstResponder(nil) } }
        }

        private static func pressed(_ event: NSEvent) {
            guard let window = event.window, window === MacPointer.mainWindow, let content = window.contentView else { return }
            // A press on a field is the field's — it puts the caret where it was pressed, and takes the keys.
            let point = content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
            if isText(content.hitTest(point)) { return }
            if MacKeyFocus.editingField != nil || MacKeyFocus.commitEditing != nil { MacKeyFocus.endEditing(); return }
            // Words selected on the page (`.textSelection`) are let go of too, so ⌘C is the settings' again.
            if window.firstResponder is NSText { window.makeFirstResponder(nil) }
        }

        /// Whether the hit view is a text field or text view, or lives in one — selectable text too.
        private static func isText(_ view: NSView?) -> Bool {
            var v = view
            while let here = v {
                if here is NSTextField || here is NSText { return true }
                v = here.superview
            }
            return false
        }
    }
}

#if DEBUG
/// The proof that a mode press makes nothing again (2026-10-27): every appearance of the bar and the
/// browser, and every mode change, as `[shell]` lines (`log show … "[shell]"`), counted.
@MainActor
enum MacShellTrace {
    private static var counts: [String: Int] = [:]
    static func appeared(_ what: String) {
        counts[what, default: 0] += 1
        NSLog("[shell] %@ appeared (#%d)", what, counts[what] ?? 0)
    }
    static func mode(_ mode: String) {
        NSLog("[shell] mode %@ · bar appeared %d · browser appeared %d", mode, counts["bar"] ?? 0, counts["browser"] ?? 0)
    }
}
#endif

/// Space on the Mac (2026-11-11): the develop page's original (`DevelopWorkspace.spaceOriginal`), from the window's
/// key (`MacShortcut.original`). The monitor hears the key go down, and again on each auto-repeat; the release is read
/// off the system's key state, which also answers for a key let go in another window. While a press is watched, every
/// further one is its repeat.
@MainActor
enum MacSpaceKey {
    private static var watching: Task<Void, Never>?
    /// The spacebar's virtual key code.
    private static let spaceKeyCode: CGKeyCode = 49

    private static var spaceDown: Bool { CGEventSource.keyState(.combinedSessionState, key: spaceKeyCode) }

    static func pressed(_ dev: MacDevelopBar) {
        // A press already watched: this is its auto-repeat.
        if watching != nil || MacAppKitEdit.isKeyRepeat { return }
        let took = dev.space(.down)
        #if DEBUG
        NSLog("[space] down · taken %d", took ? 1 : 0)
        #endif
        guard took else { return }
        watching = Task { @MainActor in
            defer { watching = nil }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(30))
                if !spaceDown { break }
            }
            #if DEBUG
            NSLog("[space] up")
            #endif
            _ = MacShellBar.shared.develop?.space(.up)
        }
    }
}
