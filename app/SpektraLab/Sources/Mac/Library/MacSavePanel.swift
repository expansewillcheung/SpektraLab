//  MacSavePanel.swift — AppKit's save panel for a new `.spkcatalog` (2026-10-24).
//
//  The owner: the person decides where a catalog lives, "we do not limit where this .spkcatalog is
//  stored". SwiftUI's `fileExporter` writes a file it is handed, and its *Replace* would put that file over an
//  existing catalog. A catalog is made by the helper instead, which refuses a place that holds a library (`exists`),
//  so only the panel's answer is wanted. Its *Replace* deletes nothing: nothing is written
//  until the helper makes the catalog, and the helper refuses a place a library is in.

import AppKit
import UniformTypeIdentifiers

@MainActor
enum MacSavePanel {
    /// The save panel, its name field `name`, in `folder`, for a catalog package; nil is Cancel.
    static func chooseCatalog(name: String, in folder: URL, message: String) async -> URL? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.directoryURL = folder
        panel.canCreateDirectories = true
        panel.treatsFilePackagesAsDirectories = false
        if let catalog = UTType(filenameExtension: "spkcatalog", conformingTo: .package) { panel.allowedContentTypes = [catalog] }
        panel.isExtensionHidden = true
        panel.message = message
        panel.prompt = L("Create")
        #if DEBUG
        shown = panel
        defer { shown = nil }
        #endif
        guard await MacOpenPanel.answer(of: panel) == .OK, let url = panel.url else { return nil }
        return CatalogSourcesStore.catalogURL(url)
    }

    #if DEBUG
    /// A check's answer instead of the panel (`--catalog-check`): the panel itself is AppKit's.
    static var debugAnswer: URL?
    /// The panel on screen, for the driver's `panel.cancel` (a scratch copy is not the front app, so a key
    /// posted to it never reaches its panel).
    static var shown: NSSavePanel?
    /// An action of the panel's (`cancel`). Its *Create* cannot be pressed this way: the panel's view is
    /// served from outside the process, `ok:` is "not implemented" and there is no default button cell.
    static func press(_ action: String) {
        guard let shown else { return }
        if action == "cancel" { shown.cancel(nil) }
        else { Log.warn(.library, "mac save panel: no such action", ["action": action]) }
    }
    #endif

    /// The place chosen, or nil (and a check's answer in a debug build).
    static func catalogPlace(name: String, in folder: URL, message: String) async -> URL? {
        #if DEBUG
        if let a = debugAnswer { return a }
        #endif
        return await chooseCatalog(name: name, in: folder, message: message)
    }
}
