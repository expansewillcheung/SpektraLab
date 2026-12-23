//  MacImportDrop.swift — pictures and folders dragged onto the window open the import page (2026-11-05).
//
//  The owner: "drag in a lot of images / a single image: if no catalog is created or opened, this
//  behaviour would automatically enter the import page, and all the existing settings still apply."
//  Until now the Mac window took no drop at all: the only drop handler was the window's wide library page
//  (`LibraryWidePage.drop`, a copy into the app library), which the Mac never shows, so a Finder drag
//  was refused in every mode — with no catalog, after a catalog was made, after an import was
//  cancelled ("the bug is persistent": nothing was ever there to take it).
//
//  Now a drop on the window, in 图库, 冲洗 or 编辑 (`MainWindowLayout`), is the Import command with the
//  Finder panel already answered: the page opens with exactly what was dropped as its picks, and every
//  choice of the page applies as it does after the panel — Include Subfolders, Exclude Duplicates, Add
//  to Catalog or a copy, the collection, the filters; with no catalog open, *Import To* is New Catalog
//  (its name and folder), as after the panel; with a catalog open (one just made by *New Catalog…*
//  among them), that catalog. A drop on the open import page adds to its picks (Capture One's Import
//  window takes a drop the same way), and a second drop before the page is up joins the first; during
//  its run, while its own Finder panel is up, or under any other page's cover or sheet, a drop is
//  refused (the cursor shows it), as is one that is plainly no picture, folder or catalog. A dropped
//  catalog or session is opened, as the panel's pick of one is.
//
//  The files are the originals, not copies: a Finder drag carries their file URLs (`public.file-url`,
//  sometimes as a file-reference URL, `file:///.file/id=…`, read as its path), and the app is not
//  sandboxed, so *Add to Catalog* references the files where they are. An app that only promises a file
//  (Photos: `NSFilePromiseReceiver`) writes it into a folder of the drop's own, the page will not
//  reference those copies (`picksAreCopies`), and the folder is removed whenever the copies are let go
//  (`discard`).
//
//  The page is one request at a time (`MacLibraryBrowser.importRequest`): a drop just after a Cancel
//  gets a new page, never the one still being taken down.

import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers

@MainActor
enum MacImportDrop {
    /// What a drop gave: the URLs, and whether any are copies the system handed over (not in place).
    struct Picks: Equatable {
        var urls: [URL]
        var copies = false

        /// `more` after these, without the ones already here.
        func adding(_ more: Picks) -> Picks {
            let known = Set(urls.map(\.standardizedFileURL))
            return Picks(urls: urls + more.urls.filter { !known.contains($0.standardizedFileURL) }, copies: copies || more.copies)
        }
    }

    /// A drop is taken now: no other page's cover or sheet is up, no import is running, and neither Import
    /// (`MacLibraryBrowser.askImport`) nor the import page is asking Finder (its answer would replace the
    /// picks). The open page itself takes one.
    static func accepts(_ router: AppRouter) -> Bool {
        let browser = MacLibraryBrowser.shared
        guard router.cover == nil, router.sheets.isEmpty, MacPointer.mainWindow?.attachedSheet == nil,
              !browser.exportAsked, !browser.moveShown,
              !browser.sourcePickerShown, !running, !browser.importFinding, open?.finderUp != true else { return false }
        return true
    }

    /// The import page's session while it is open (`MacImportFlow`).
    static weak var open: MacImportSession?
    /// An import's run is in hand: a drop then is refused, not queued.
    static var running: Bool { open?.progress != nil }

    /// The window's drop, and the import page's: the pasteboard's files, then `receive`. True when the drop
    /// is taken. What the pasteboard holds is asked in the drop's own call (it is the drag's no longer once that
    /// returns); the files are looked at, and the promised ones waited for, after it, while the window says how many.
    static func perform(_ board: NSPasteboard, router: AppRouter) -> Bool {
        guard accepts(router), !(board.pasteboardItems ?? []).isEmpty else { return false }
        let held = holds(board)
        let browser = MacLibraryBrowser.shared
        browser.dropReading = held.items
        Task {
            let t0 = ContinuousClock.now
            let picks = await read(held)
            browser.dropReading = nil
            let d = ContinuousClock.now - t0
            Log.note(.library, "mac import: dropped", ["files": picks.urls.count, "items": held.items, "copies": picks.copies,
                                                       "ms": Int(d.components.seconds * 1000 + d.components.attoseconds / 1_000_000_000_000_000)])
            if picks.urls.isEmpty {
                nothingToImport(held)
                return
            }
            receive(picks, router: router)
        }
        return true
    }

    /// The one way in after the files are read (the driver's `import.drop` and the checks call it too):
    /// the picks are handed to the import page, which opens if it is not open. A drop the page has not
    /// taken yet is joined, never replaced; one refused now is let go (its copies removed).
    static func receive(_ picks: Picks, router: AppRouter) {
        guard !picks.urls.isEmpty else { return }
        guard accepts(router) else { discard(picks.urls); return }
        let browser = MacLibraryBrowser.shared
        browser.droppedPicks = browser.droppedPicks.map { $0.adding(picks) } ?? picks
        // A new request if none (a page being taken down is not one); open, the page adds them (`onChange`);
        // asked, not yet up, it takes them as it appears.
        browser.importAsked = true
    }

    /// A drop not taken by the page that closes: let go, with any temporary copies.
    static func letGo() {
        let browser = MacLibraryBrowser.shared
        if let left = browser.droppedPicks { discard(left.urls) }
        browser.droppedPicks = nil
    }

    /// Nothing dropped was a picture, a folder or a catalog: said where the person is looking.
    private static func nothingToImport(_ held: Held) {
        Log.warn(.library, "mac import: a drop held nothing to import",
                 ["types": held.types.joined(separator: ",")])
        let words = L("Only pictures, folders of pictures and catalogs can be imported.")
        if let page = open, !page.closed {
            page.say(words)
        } else {
            let actions = MacLibraryActions.shared
            actions.refusalTitle = L("Nothing to Import")
            actions.refusal = words
        }
    }

    // MARK: - what a drop may hold

    /// What a drag offers, before anything is read (`MacDropOffer`). A file from Finder carries its file URL and no
    /// type of its own, so the file is asked for it; a promise names the type of the file it will make.
    static func verdict(_ board: NSPasteboard, local: Bool) -> MacDropVerdict {
        if local { return .inApp }
        var items: [[String]] = []
        for item in board.pasteboardItems ?? [] {
            let ids = types(of: item)
            // One the page takes is enough: 800 files are not all asked.
            if MacDropOffer.verdict(local: false, items: [ids]).takes { return .files }
            items.append(ids)
        }
        return MacDropOffer.verdict(local: false, items: items)
    }

    private static let promisedType = NSPasteboard.PasteboardType("com.apple.pasteboard.promised-file-content-type")

    /// An item's types as `MacDropOffer` reads them.
    private static func types(of item: NSPasteboardItem) -> [String] {
        if let text = item.string(forType: .fileURL), let url = URL(string: text).flatMap(pathURL) {
            let own = (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType
            return [UTType.fileURL.identifier] + (own.map { [$0.identifier] } ?? [])
        }
        let ids = item.types.map(\.rawValue)
        guard let promise = ids.first(where: MacDropOffer.isPromise) else { return ids }
        return [promise] + (item.string(forType: promisedType).map { [$0] } ?? [])
    }

    /// A dropped file the page can take: a folder (walked by the scan), a catalog or session (opened), or
    /// a picture by the scan's own classification (`MacImportScan.classify`).
    nonisolated static func usable(_ url: URL) -> Bool {
        if MacLibraryDocuments.kind(of: url) != nil { return true }
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true { return true }
        if case .picture = MacImportScan.classify(url, type: nil) { return true }
        return false
    }

    // MARK: - reading the pasteboard

    /// Where a drop's temporary copies go: `<root>/<drop>/<file>/<name>`.
    nonisolated static var tempRoot: URL {
        FileManager.default.temporaryDirectory.appending(path: "SpektraLab Drops")
    }

    /// What a drop's pasteboard holds, in its order: files where they are, and promises already called in.
    struct Held: Sendable {
        enum Part: Sendable { case file(URL), promise(Promise) }
        var parts: [Part] = []
        var items = 0
        /// The items' types, for the log.
        var types: [String] = []
    }

    /// An app's promise of files, being kept: their URLs once the app has written them.
    final class Promise: @unchecked Sendable {
        private let lock = NSLock()
        private var urls: [URL] = []
        private var heard = 0
        private var expected: Int?
        private var waiting: CheckedContinuation<[URL], Never>?
        /// Kept until its files have come.
        private let receiver: NSFilePromiseReceiver

        /// Called in under `folder` (made here). In the drop's own call: the promise is the drag's.
        @MainActor
        init(_ receiver: NSFilePromiseReceiver, folder: URL) {
            self.receiver = receiver
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            receiver.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: Self.queue) { @Sendable url, error in
                if let error { Log.warn(.library, "mac drop: a promised file did not come", ["error": error.localizedDescription]) }
                self.came(error == nil ? url : nil)
            }
            // How many it promised is known once it is called in; one reader's call each.
            expect(max(receiver.fileNames.count, 1))
        }

        private static let queue: OperationQueue = {
            let q = OperationQueue()
            q.qualityOfService = .userInitiated
            return q
        }()

        private func came(_ url: URL?) {
            lock.lock()
            if let url { urls.append(url) }
            heard += 1
            finish()
        }
        private func expect(_ n: Int) {
            lock.lock()
            expected = n
            finish()
        }
        /// Unlocks, and tells the reader when every file has come.
        private func finish() {
            let out = expected.map { heard >= $0 } == true ? urls : nil
            let tell = out == nil ? nil : waiting
            if out != nil { waiting = nil }
            lock.unlock()
            if let out { tell?.resume(returning: out) }
        }

        func files() async -> [URL] {
            await withCheckedContinuation { c in
                lock.lock()
                waiting = c
                finish()
            }
        }
    }

    /// The pasteboard's files and promises: an item with a file URL is that file where it is, else what it promises.
    static func holds(_ board: NSPasteboard) -> Held {
        let keep = tempRoot.appending(path: UUID().uuidString)
        let items = board.pasteboardItems ?? []
        var held = Held(items: items.count, types: Array(Set(items.flatMap { $0.types.map(\.rawValue) })).sorted())
        let objects = board.readObjects(forClasses: [NSURL.self, NSFilePromiseReceiver.self], options: [.urlReadingFileURLsOnly: true]) ?? []
        for object in objects {
            if let receiver = object as? NSFilePromiseReceiver {
                held.parts.append(.promise(Promise(receiver, folder: keep.appending(path: UUID().uuidString))))
            } else if let url = (object as? URL).flatMap(pathURL) {
                held.parts.append(.file(url))
            }
        }
        return held
    }

    /// The files of a drop, in its order: one that is no picture, folder or catalog is left out (a copy made for it
    /// removed). Off the main thread: each file is looked at.
    nonisolated static func read(_ held: Held) async -> Picks {
        var found: [(url: URL, copied: Bool)] = []
        for part in held.parts {
            switch part {
            case .file(let url): found.append((url, false))
            case .promise(let promise): found += apart(await promise.files()).map { (url: $0, copied: true) }
            }
        }
        var picks = Picks(urls: [])
        var dropped: [URL] = []
        var seen = Set<String>()     // a set: a scan of the list per file cost 0.4 s at 400 files (measured)
        for (url, copied) in found {
            guard usable(url) else { if copied { dropped.append(url) }; continue }
            guard seen.insert(url.standardizedFileURL.path).inserted else { continue }
            picks.urls.append(url)
            picks.copies = picks.copies || copied
        }
        discard(dropped)
        return picks
    }

    /// Files one promise wrote beside each other, each in a folder of its own, as `discard` removes them.
    nonisolated private static func apart(_ urls: [URL]) -> [URL] {
        guard urls.count > 1 else { return urls.map(\.standardizedFileURL) }
        let fm = FileManager.default
        return urls.map { url in
            let folder = url.deletingLastPathComponent().deletingLastPathComponent().appending(path: UUID().uuidString)
            let target = folder.appending(path: url.lastPathComponent)
            do {
                try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                try fm.moveItem(at: url, to: target)
                return target.standardizedFileURL
            } catch { return url.standardizedFileURL }
        }
    }

    /// A file URL as a path URL: a file-reference URL resolved (nil when the file is gone). Measured
    /// 2026-11-05: Swift's `URL` already resolves a reference wherever one is made or bridged, so this
    /// is a guard for one that arrives unresolved (a vanished file's), not the thing that resolves them.
    nonisolated static func pathURL(_ url: URL) -> URL? {
        guard url.isFileURL else { return nil }
        if (url as NSURL).isFileReferenceURL() { return (url as NSURL).filePathURL?.standardizedFileURL }
        return url.standardizedFileURL
    }

    /// Removes the temporary copies among `urls` (anything else is left alone): each copy's folder, and
    /// its drop's folder once empty.
    nonisolated static func discard(_ urls: [URL]) {
        let root = tempRoot.standardizedFileURL.path + "/"
        let fm = FileManager.default
        for url in urls {
            let path = url.standardizedFileURL.path
            // `<drop>/<file>/<name>` below the root, and nothing shallower.
            guard path.hasPrefix(root), path.dropFirst(root.count).split(separator: "/").count >= 3 else { continue }
            let file = url.standardizedFileURL.deletingLastPathComponent()
            try? fm.removeItem(at: file)
            let drop = file.deletingLastPathComponent()
            if (try? fm.contentsOfDirectory(atPath: drop.path))?.isEmpty == true { try? fm.removeItem(at: drop) }
        }
    }
}

/// Whether a drop zone's 松手即导入 note is up (`MacDropNoteState`), for the view that draws it.
@MainActor
@Observable
final class MacImportDropWatch {
    private(set) var note = MacDropNoteState()
    var shown: Bool { note.shown }

    func apply(_ change: (inout MacDropNoteState) -> Void) {
        var next = note
        change(&next)
        if next != note { note = next }
    }
}

extension View {
    /// The window's, or the import page's, drop target for 松手即导入 (`MacDropOffer`): `watch` says when
    /// its note is up.
    func macImportDropZone(router: AppRouter, watch: MacImportDropWatch) -> some View {
        modifier(MacImportDropTarget(router: router, watch: watch))
    }
}

/// The zone takes drags only while its page is the top one: under a cover (the crop, Culling, the import page itself)
/// a page has no drop target at all.
private struct MacImportDropTarget: ViewModifier {
    let router: AppRouter
    let watch: MacImportDropWatch
    @Environment(\.coverLevel) private var level
    @State private var covers = WindowCovers.shared

    func body(content: Content) -> some View {
        content.background { MacImportDropZone(router: router, watch: watch, active: covers.stack.count == level) }
    }
}

/// The drop target itself (2026-11-09, PRD-C): a view over the whole window that hears AppKit's drags and no click
/// (`NSDraggingDestination`), so it hears every drag over any part of the page, whatever scale the page is drawn at.
/// Unlike SwiftUI's `onDrop` a drag says whether it began in this app (`draggingSource`) and always says it has ended
/// (`draggingEnded`). A drag of a kind the page takes (`MacDropOffer`) shows the note while the target takes drops
/// (`MacImportDrop.accepts`), and is refused while it does not; one of files that are not pictures is refused. It asks
/// for files and promises of files only: anything else (a drag of the app's own type, a web page's picture, text) is not
/// this target's at all, and goes to whatever is under it.
struct MacImportDropZone: NSViewRepresentable {
    let router: AppRouter
    let watch: MacImportDropWatch
    let active: Bool

    func makeCoordinator() -> Coordinator { Coordinator(router: router, watch: watch) }

    func makeNSView(context: Context) -> Anchor {
        let anchor = Anchor()
        anchor.coordinator = context.coordinator
        return anchor
    }

    func updateNSView(_ anchor: Anchor, context: Context) {
        context.coordinator.router = router
        context.coordinator.active = active
        context.coordinator.place(in: anchor.window)
    }

    static func dismantleNSView(_ anchor: Anchor, coordinator: Coordinator) { coordinator.detach() }

    /// Placed in the zone's page: finds the window it is in.
    final class Anchor: NSView {
        weak var coordinator: Coordinator?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            coordinator?.place(in: window)
        }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    /// Over the window's content. AppKit looks for a drag's target by the types views register, not by `hitTest`.
    final class Catcher: NSView {
        weak var coordinator: Coordinator?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func isAccessibilityElement() -> Bool { false }

        override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { coordinator?.entered(sender) ?? [] }
        override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { coordinator?.updated(sender) ?? [] }
        override func draggingExited(_ sender: (any NSDraggingInfo)?) { coordinator?.watch.apply { $0.exited() } }
        override func draggingEnded(_ sender: any NSDraggingInfo) { coordinator?.watch.apply { $0.ended() } }
        override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool { true }
        override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool { coordinator?.dropped(sender) ?? false }
    }

    @MainActor
    final class Coordinator: NSObject {
        var router: AppRouter
        let watch: MacImportDropWatch
        var active = false
        private var catcher: Catcher?
        private var monitor: Any?
        private var observers: [NSObjectProtocol] = []
        /// What the drag over the window offers, asked once a drag (its files' types are read from the disk).
        private var asked: (drag: Int, verdict: MacDropVerdict)?

        init(router: AppRouter, watch: MacImportDropWatch) {
            self.router = router
            self.watch = watch
            super.init()
            // The app no longer in front: no drag of its is over it. (A backstop: a drag's end is heard.)
            for name in [NSApplication.willResignActiveNotification, NSApplication.didHideNotification] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.interrupt("the app left the front") }
                })
            }
        }

        deinit {
            for o in observers { NotificationCenter.default.removeObserver(o) }
            if let monitor { NSEvent.removeMonitor(monitor) }
        }

        /// On `window` while the page is the top one; off it otherwise.
        func place(in window: NSWindow?) {
            guard active, let content = window?.contentView else { detach(); return }
            guard catcher?.superview !== content else { return }
            detach()
            let view = Catcher(frame: content.bounds)
            view.coordinator = self
            view.autoresizingMask = [.width, .height]
            view.registerForDraggedTypes([.fileURL] + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) })
            content.addSubview(view, positioned: .above, relativeTo: nil)
            catcher = view
            // A click or a key anywhere: a note still up then belongs to no drag (a backstop).
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .keyDown]) { [weak self] event in
                let why = event.type == .keyDown ? "a key" : "a click"
                MainActor.assumeIsolated { self?.interrupt(why) }
                return event
            }
            Log.note(.library, "mac drop: zone attached", ["size": [Int(content.bounds.width), Int(content.bounds.height)]])
        }

        func detach() {
            catcher?.removeFromSuperview()
            catcher = nil
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            asked = nil
            // After the view update this may be called in, which the note's own view reads.
            if watch.note.over { DispatchQueue.main.async { [watch] in watch.apply { $0.ended() } } }
        }

        func interrupt(_ why: String) {
            guard watch.shown else { return }
            watch.apply { $0.interrupted() }
            Log.note(.library, "mac import: the drop note taken down", ["by": why])
        }

        private func verdict(_ drag: any NSDraggingInfo) -> MacDropVerdict {
            if let asked, asked.drag == drag.draggingSequenceNumber { return asked.verdict }
            let v = MacImportDrop.verdict(drag.draggingPasteboard, local: drag.draggingSource != nil)
            asked = (drag.draggingSequenceNumber, v)
            return v
        }

        private func operation(_ drag: any NSDraggingInfo, taken: Bool) -> NSDragOperation {
            guard taken else { return [] }
            return drag.draggingSourceOperationMask.contains(.copy) ? .copy : drag.draggingSourceOperationMask.intersection(.generic)
        }

        func entered(_ drag: any NSDraggingInfo) -> NSDragOperation {
            let v = verdict(drag), ok = MacImportDrop.accepts(router)
            // What a drag carries, as the zone is asked about it (2026-11-10: "the drag to import is completely gone").
            Log.note(.library, "mac drop: entered", ["verdict": v.rawValue, "accepts": ok, "local": drag.draggingSource != nil,
                "types": (drag.draggingPasteboard.types ?? []).map(\.rawValue).joined(separator: ",")])
            watch.apply { $0.entered(v, accepting: ok) }
            return operation(drag, taken: v.takes && ok)
        }

        func updated(_ drag: any NSDraggingInfo) -> NSDragOperation {
            let v = verdict(drag), ok = MacImportDrop.accepts(router)
            // An update after a click took the note down brings nothing back (`MacDropNoteState.updated`).
            watch.apply { $0.updated(v, accepting: ok) }
            return operation(drag, taken: v.takes && ok)
        }

        func dropped(_ drag: any NSDraggingInfo) -> Bool {
            let v = verdict(drag)
            Log.note(.library, "mac drop: dropped", ["verdict": v.rawValue, "items": drag.numberOfValidItemsForDrop])
            watch.apply { $0.dropped() }
            guard v.takes else { return false }
            return MacImportDrop.perform(drag.draggingPasteboard, router: router)
        }
    }
}

#if DEBUG
extension MacImportDrop {
    /// A drop of `urls` as Finder's drag makes it: a pasteboard of its own with their file URLs, for the checks
    /// (posted pointer events begin no drag of Finder's).
    static func dropFromFinder(_ urls: [URL], router: AppRouter) -> Bool {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.clearContents()
        board.writeObjects(urls.map { $0 as NSURL })
        return perform(board, router: router)
    }
}
#endif
