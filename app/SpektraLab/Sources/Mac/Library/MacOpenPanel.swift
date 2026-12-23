// A native picker for pictures, folders and library documents. SwiftUI's fileImporter
// takes a filter, which greys out Capture One packages; unregistered .spkcatalog directories must also remain selectable.
import AppKit
import UniformTypeIdentifiers

@MainActor
enum MacOpenPanel {
    #if DEBUG
    /// A check's answer instead of the panel, for Import's sources (`MacLibraryBrowser.askImport`): the panel
    /// is AppKit's, served from outside the process, and a check in the background cannot press it. `nil`
    /// (none set) shows the real panel; `.some(nil)` is Cancel; `.some(urls)` is those picked. Taken once.
    static var debugAnswer: [URL]??
    /// The answer comes after this long, as a person's would.
    static var debugAnswerAfter: Duration = .zero
    #endif

    /// Folders, pictures and library documents for Import, several (`MacLibraryBrowser.askImport`).
    static func chooseSources() async -> [URL]? {
        #if DEBUG
        if let answer = debugAnswer {
            debugAnswer = nil
            try? await Task.sleep(for: debugAnswerAfter)
            return answer
        }
        #endif
        return await choose(multiple: true)
    }

    static func choose(multiple: Bool) async -> [URL]? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = multiple
        panel.treatsFilePackagesAsDirectories = false
        panel.prompt = L("Open")
        // No content-type filter: source classification owns acceptance. This also works before the
        // system has registered SpektraLab's document types, instead of silently greying a library out.
        return await present(panel)
    }

    /// One folder, for Locate Missing Originals' Choose Folder… (`MacRelink.choose`): folders only, packages closed (a
    /// catalog is never a folder of originals).
    static func chooseFolder() async -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.prompt = L("Choose")
        return await present(panel)?.first
    }

    /// One Adobe lens profile (`.lcp`) for 镜头校正's Add .lcp File… and Settings' Add .lcp…: files only, filtered to
    /// the extension (Adobe registers no type for it, so it is matched by name).
    static func chooseLensProfile() async -> URL? {
        await chooseFiles([UTType(filenameExtension: "lcp") ?? UTType(exportedAs: "com.adobe.lens-profile", conformingTo: .xml)],
                          multiple: false, prompt: L("Add"))?.first
    }

    /// PNG files for Settings › Watermarks' Add…: files only, several at once, filtered to PNG. The filter is the panel's
    /// courtesy; the library checks every file by its content (`WatermarkStore.validate`).
    static func choosePNGs() async -> [URL]? { await chooseFiles([.png], multiple: true, prompt: L("Add")) }

    /// Files of `types` (any, where there is none).
    static func chooseFiles(_ types: [UTType], multiple: Bool, prompt: String) async -> [URL]? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = multiple
        panel.prompt = prompt
        if !types.isEmpty { panel.allowedContentTypes = types }
        return await present(panel)
    }

    private static func present(_ panel: NSOpenPanel) async -> [URL]? {
        await answer(of: panel) == .OK ? panel.urls : nil
    }

    /// The panel as a sheet of the window in front (over a sheet of the app's, where one is up), or by itself where the
    /// app has no window.
    static func answer(of panel: NSSavePanel) async -> NSApplication.ModalResponse {
        var host = MacPointer.mainWindow
        while let sheet = host?.attachedSheet { host = sheet }
        return await withCheckedContinuation { (continuation: CheckedContinuation<NSApplication.ModalResponse, Never>) in
            let done: (NSApplication.ModalResponse) -> Void = { continuation.resume(returning: $0) }
            if let host { panel.beginSheetModal(for: host, completionHandler: done) } else { panel.begin(completionHandler: done) }
        }
    }
}
